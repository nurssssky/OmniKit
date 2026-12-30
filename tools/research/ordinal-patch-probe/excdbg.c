#include <mach/mach.h>
#include <mach/exc.h>
#include <mach-o/dyld_images.h>
#include <mach-o/loader.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static task_t g_task = MACH_PORT_NULL;
static mach_port_t g_exc_port = MACH_PORT_NULL;

static kern_return_t tr(task_t t, uint64_t a, void *b, vm_size_t n) {
    vm_size_t got = 0;
    return (vm_read_overwrite(t, (vm_address_t)a, n, (vm_address_t)b, &got) == KERN_SUCCESS && got == n)
           ? KERN_SUCCESS : KERN_FAILURE;
}
static kern_return_t tw(task_t t, uint64_t a, const void *b, vm_size_t n) {
    return vm_write(t, (vm_address_t)a, (vm_offset_t)b, (mach_msg_type_number_t)n);
}

static void resolve_addr(task_t t, uint64_t addr, const char *label) {
    task_dyld_info_data_t dyld_info;
    mach_msg_type_number_t cnt = TASK_DYLD_INFO_COUNT;
    if (task_info(t, TASK_DYLD_INFO, (task_info_t)&dyld_info, &cnt) != KERN_SUCCESS) {
        printf("  %s: 0x%llx (no dyld info)\n", label, (unsigned long long)addr);
        return;
    }
    struct dyld_all_image_infos infos;
    if (tr(t, dyld_info.all_image_info_addr, &infos, sizeof(infos)) != KERN_SUCCESS) {
        printf("  %s: 0x%llx (bad infos)\n", label, (unsigned long long)addr);
        return;
    }
    uint64_t best_base = 0;
    char best_path[256] = {0};
    for (uint32_t i = 0; i < infos.infoArrayCount && i < 2048; i++) {
        struct dyld_image_info ii;
        if (tr(t, (uint64_t)infos.infoArray + (uint64_t)i * sizeof(ii), &ii, sizeof(ii)) != KERN_SUCCESS)
            break;
        uint64_t base = (uint64_t)ii.imageLoadAddress;
        if (base <= addr && base > best_base) {
            best_base = base;
            memset(best_path, 0, sizeof(best_path));
            if (tr(t, (uint64_t)ii.imageFilePath, best_path, sizeof(best_path) - 1) != KERN_SUCCESS) {
                for (size_t k = 0; k < sizeof(best_path) - 1; k++) {
                    if (tr(t, (uint64_t)ii.imageFilePath + k, &best_path[k], 1) != KERN_SUCCESS || best_path[k] == 0)
                        break;
                }
            }
        }
    }
    if (best_base) {
        printf("  %s: 0x%llx -> %s + 0x%llx\n", label, (unsigned long long)addr, best_path,
               (unsigned long long)(addr - best_base));
    } else {
        printf("  %s: 0x%llx -> (no image)\n", label, (unsigned long long)addr);
    }
}

static void dump_mem(task_t t, uint64_t addr, const char *label) {
    uint64_t words[8] = {0};
    if (addr < 0x10000 || tr(t, addr, words, sizeof(words)) != KERN_SUCCESS) {
        printf("  mem[%s=0x%llx]: (unreadable)\n", label, (unsigned long long)addr);
        return;
    }
    printf("  mem[%s=0x%llx]: %016llx %016llx %016llx %016llx\n",
           label, (unsigned long long)addr,
           (unsigned long long)words[0], (unsigned long long)words[1],
           (unsigned long long)words[2], (unsigned long long)words[3]);
    printf("                   %016llx %016llx %016llx %016llx\n",
           (unsigned long long)words[4], (unsigned long long)words[5],
           (unsigned long long)words[6], (unsigned long long)words[7]);
}

static void *exc_thread(void *arg) {
    (void)arg;
    struct {
        mach_msg_header_t hdr;
        uint8_t body[1024];
    } msg;
    kern_return_t kr = mach_msg(&msg.hdr, MACH_RCV_MSG, 0, sizeof(msg), g_exc_port,
                                MACH_MSG_TIMEOUT_NONE, MACH_PORT_NULL);
    if (kr != KERN_SUCCESS) return NULL;
    // Parse mach_exception_raise (EXCEPTION_DEFAULT | MACH_EXCEPTION_CODES):
    // body+0:  msgh_descriptor_count (4)
    // body+4:  thread port descriptor (12)
    // body+16: task port descriptor (12)
    // body+28: NDR (8)
    // body+36: exception (4)
    // body+40: codeCnt (4)
    // body+44: code[0..1] (8 bytes each)
    uint32_t exc_type = 0, code_cnt = 0;
    uint64_t code0 = 0, code1 = 0;
    memcpy(&exc_type, msg.body + 36, 4);
    memcpy(&code_cnt, msg.body + 40, 4);
    if (code_cnt >= 1) memcpy(&code0, msg.body + 44, 8);
    if (code_cnt >= 2) memcpy(&code1, msg.body + 52, 8);
    printf("EXC type=%u code_cnt=%u code0=0x%llx code1=0x%llx\n",
           exc_type, code_cnt, (unsigned long long)code0, (unsigned long long)code1);

    // Get thread port from descriptor 0 (at body+4)
    mach_msg_port_descriptor_t *desc = (mach_msg_port_descriptor_t *)(msg.body + 4);
    mach_port_t thread = desc[0].name;
    arm_thread_state64_t ts;
    mach_msg_type_number_t ts_cnt = ARM_THREAD_STATE64_COUNT;
    if (thread_get_state(thread, ARM_THREAD_STATE64, (thread_state_t)&ts, &ts_cnt) == KERN_SUCCESS) {
        uint64_t pc = arm_thread_state64_get_pc(ts);
        uint64_t lr = arm_thread_state64_get_lr(ts);
        uint64_t fp = arm_thread_state64_get_fp(ts);
        uint64_t sp = arm_thread_state64_get_sp(ts);
        printf("REGS:\n");
        for (int i = 0; i < 29; i += 4) {
            printf("  x%-2d=%016llx", i, (unsigned long long)ts.__x[i]);
            for (int j = i + 1; j < i + 4 && j < 29; j++)
                printf("  x%-2d=%016llx", j, (unsigned long long)ts.__x[j]);
            printf("\n");
        }
        printf("  fp=%016llx  sp=%016llx  lr=%016llx  pc=%016llx\n",
               (unsigned long long)fp, (unsigned long long)sp,
               (unsigned long long)lr, (unsigned long long)pc);
        printf("IMAGES:\n");
        resolve_addr(g_task, pc, "pc");
        resolve_addr(g_task, lr, "lr");
        resolve_addr(g_task, ts.__x[16], "x16");
        resolve_addr(g_task, ts.__x[17], "x17");
        resolve_addr(g_task, ts.__x[11], "x11");
        resolve_addr(g_task, ts.__x[0], "x0");
        resolve_addr(g_task, ts.__x[1], "x1");
        resolve_addr(g_task, ts.__x[2], "x2");
        uint64_t x2_10 = 0;
        if (ts.__x[2] > 0x10000 && tr(g_task, ts.__x[2] + 0x10, &x2_10, 8) == KERN_SUCCESS) {
            resolve_addr(g_task, x2_10, "[x2+0x10]");
            dump_mem(g_task, x2_10, "[x2+0x10]");
        }
        // Print Swift nominal type name if x4 or x1 looks like Struct metadata (flags == 0x200)
        for (int ri = 0; ri < 2; ri++) {
            uint64_t m = (ri == 0) ? ts.__x[4] : ts.__x[1];
            uint64_t flags = 0, desc = 0;
            if (m > 0x10000 && tr(g_task, m, &flags, 8) == KERN_SUCCESS && flags == 0x200 &&
                tr(g_task, m + 8, &desc, 8) == KERN_SUCCESS && desc > 0x10000) {
                int32_t rel_name = 0;
                if (tr(g_task, desc + 8, &rel_name, 4) == KERN_SUCCESS) {
                    uint64_t na = (uint64_t)((int64_t)(desc + 8) + rel_name);
                    char tname[128] = {0};
                    tr(g_task, na, tname, sizeof(tname) - 1);
                    printf("  x%d type_name (desc=0x%llx): %s\n", (ri == 0 ? 4 : 1),
                           (unsigned long long)desc, tname);
                    int32_t rel_parent = 0;
                    if (tr(g_task, desc + 4, &rel_parent, 4) == KERN_SUCCESS && rel_parent != 0) {
                        uint64_t pdesc = (uint64_t)((int64_t)(desc + 4) + rel_parent);
                        int32_t rel_pname = 0;
                        if (tr(g_task, pdesc + 8, &rel_pname, 4) == KERN_SUCCESS) {
                            uint64_t pna = (uint64_t)((int64_t)(pdesc + 8) + rel_pname);
                            char pname[128] = {0};
                            tr(g_task, pna, pname, sizeof(pname) - 1);
                            printf("  x%d parent_name (desc=0x%llx): %s\n", (ri == 0 ? 4 : 1),
                                   (unsigned long long)pdesc, pname);
                        }
                    }
                }
            }
        }
        printf("MEM:\n");
        dump_mem(g_task, ts.__x[2], "x2");
        dump_mem(g_task, pc, "pc");
        dump_mem(g_task, ts.__x[0], "x0");
        dump_mem(g_task, ts.__x[1], "x1");
        dump_mem(g_task, ts.__x[17], "x17");
        dump_mem(g_task, ts.__x[11], "x11");
        dump_mem(g_task, ts.__x[16], "x16");
        dump_mem(g_task, ts.__x[16] + 64, "x16+64");
        dump_mem(g_task, lr - 32, "lr-32");
        dump_mem(g_task, lr, "lr");
        dump_mem(g_task, ts.__x[19], "x19");
        printf("BACKTRACE:\n");
        uint64_t cur_fp = fp;
        for (int f = 0; f < 16 && cur_fp > 0x10000; f++) {
            uint64_t frame[2] = {0, 0};
            if (tr(g_task, cur_fp, frame, sizeof(frame)) != KERN_SUCCESS) break;
            char lbl[16];
            snprintf(lbl, sizeof(lbl), "bt%d", f);
            resolve_addr(g_task, frame[1], lbl);
            if (frame[0] <= cur_fp) break;
            cur_fp = frame[0];
        }
    }
    fflush(stdout);
    task_terminate(g_task);
    return NULL;
}

static uint64_t find_exec_base(task_t t) {
    vm_address_t c = 0;
    while (1) {
        vm_size_t sz = 0;
        vm_region_basic_info_data_64_t info;
        mach_msg_type_number_t cnt = VM_REGION_BASIC_INFO_COUNT_64;
        mach_port_t obj = MACH_PORT_NULL;
        if (vm_region_64(t, &c, &sz, VM_REGION_BASIC_INFO_64, (vm_region_info_t)&info, &cnt, &obj) != KERN_SUCCESS)
            break;
        if (info.protection & VM_PROT_READ) {
            struct mach_header_64 h;
            if (tr(t, c, &h, sizeof(h)) == KERN_SUCCESS && h.magic == MH_MAGIC_64 && h.filetype == MH_EXECUTE)
                return c;
        }
        c += sz;
    }
    return 0;
}

static int patch_path(task_t t, uint64_t base, const char *old_name, const char *new_path) {
    struct mach_header_64 h;
    if (tr(t, base, &h, sizeof(h)) != KERN_SUCCESS) return -1;
    uint64_t cmd = base + sizeof(h);
    for (uint32_t i = 0; i < h.ncmds; i++) {
        struct load_command lc;
        if (tr(t, cmd, &lc, sizeof(lc)) != KERN_SUCCESS) return -1;
        if (lc.cmd == LC_LOAD_DYLIB || lc.cmd == LC_LOAD_WEAK_DYLIB ||
            lc.cmd == LC_REEXPORT_DYLIB || lc.cmd == (LC_LOAD_DYLIB | LC_REQ_DYLD) ||
            lc.cmd == (LC_LOAD_WEAK_DYLIB | LC_REQ_DYLD)) {
            struct dylib_command dc;
            if (tr(t, cmd, &dc, sizeof(dc)) == KERN_SUCCESS) {
                uint64_t na = cmd + dc.dylib.name.offset;
                char name[512] = {0};
                for (size_t k = 0; k + 1 < sizeof(name); k++) {
                    if (tr(t, na + k, &name[k], 1) != KERN_SUCCESS || name[k] == 0) break;
                }
                if (strcmp(name, old_name) == 0) {
                    size_t cap = lc.cmdsize - 24;
                    if (strlen(new_path) + 1 > cap) return -1;
                    uint64_t pg = na & ~(uint64_t)0x3fff;
                    if (vm_protect(t, (vm_address_t)pg, 0x4000, FALSE, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS)
                        return -1;
                    char buf[512] = {0};
                    memcpy(buf, new_path, strlen(new_path));
                    return tw(t, na, buf, cap) == KERN_SUCCESS ? 0 : -1;
                }
            }
        }
        cmd += lc.cmdsize;
    }
    return -1;
}

static int clear_dc_ro(task_t t, uint64_t base) {
    struct mach_header_64 h;
    if (tr(t, base, &h, sizeof(h)) != KERN_SUCCESS) return -1;
    uint64_t cmd = base + sizeof(h);
    for (uint32_t i = 0; i < h.ncmds; i++) {
        struct load_command lc;
        if (tr(t, cmd, &lc, sizeof(lc)) != KERN_SUCCESS) return -1;
        if (lc.cmd == LC_SEGMENT_64) {
            struct segment_command_64 sg;
            if (tr(t, cmd, &sg, sizeof(sg)) != KERN_SUCCESS) return -1;
            if (strncmp(sg.segname, "__DATA_CONST", 16) == 0) {
                uint64_t fa = cmd + offsetof(struct segment_command_64, flags);
                uint32_t nf = sg.flags & ~(uint32_t)SG_READ_ONLY;
                uint64_t pg = fa & ~(uint64_t)0x3fff;
                if (vm_protect(t, (vm_address_t)pg, 0x4000, FALSE, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS)
                    return -1;
                return tw(t, fa, &nf, sizeof(nf)) == KERN_SUCCESS ? 0 : -1;
            }
        }
        cmd += lc.cmdsize;
    }
    return -1;
}

int main(int argc, char **argv) {
    if (argc < 2) return 2;
    char **env = calloc((size_t)(argc + 1), sizeof(char *));
    for (int i = 2; i < argc; i++) env[i - 2] = argv[i];
    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_START_SUSPENDED);
    char *cargv[] = { argv[1], NULL };
    pid_t pid = 0;
    if (posix_spawn(&pid, argv[1], NULL, &attr, cargv, env) != 0) return 2;
    kern_return_t kr = task_for_pid(mach_task_self(), pid, &g_task);
    for (int i = 0; i < 100 && kr != KERN_SUCCESS; i++) {
        usleep(20000);
        kr = task_for_pid(mach_task_self(), pid, &g_task);
    }
    if (kr != KERN_SUCCESS) { kill(pid, SIGKILL); return 1; }
    uint64_t base = find_exec_base(g_task);
    const char *pairs = getenv("OMNIKIT_PATHPAIRS");
    if (pairs) {
        char *cp = strdup(pairs), *save = NULL;
        for (char *it = strtok_r(cp, ";", &save); it; it = strtok_r(NULL, ";", &save)) {
            char *ar = strstr(it, "=>");
            if (ar) { *ar = 0; patch_path(g_task, base, it, ar + 2); }
        }
        free(cp);
    }
    clear_dc_ro(g_task, base);
    mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &g_exc_port);
    mach_port_insert_right(mach_task_self(), g_exc_port, g_exc_port, MACH_MSG_TYPE_MAKE_SEND);
    kr = task_set_exception_ports(g_task, EXC_MASK_BAD_ACCESS | EXC_MASK_BAD_INSTRUCTION | EXC_MASK_BREAKPOINT | EXC_MASK_CRASH,
                                  g_exc_port, EXCEPTION_DEFAULT | MACH_EXCEPTION_CODES, ARM_THREAD_STATE64);
    printf("set_exception_ports=%d\n", kr);
    fflush(stdout);
    pthread_t th;
    pthread_create(&th, NULL, exc_thread, NULL);
    task_resume(g_task);
    int st = 0;
    waitpid(pid, &st, 0);
    pthread_join(th, NULL);
    return 0;
}
