#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach/mach.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static uint64_t find_image_mh(const char *substr) {
    uint32_t cnt = _dyld_image_count();
    for (uint32_t i = 0; i < cnt; i++) {
        const char *n = _dyld_get_image_name(i);
        if (n && strstr(n, substr)) {
            return (uint64_t)_dyld_get_image_header(i);
        }
    }
    return 0;
}

__attribute__((constructor))
static void fixtq2_init(void) {
    uint64_t mh = find_image_mh("Claude.app/Claude");
    uint64_t conc = find_image_mh("libConc_orig.dylib");
    if (!mh || !conc) {
        fprintf(stderr, "FIXTQ2 missing mh=0x%llx conc=0x%llx\n",
                (unsigned long long)mh, (unsigned long long)conc);
        return;
    }
    // Stub descriptors in libConc_orig.dylib that are out-of-bounds for iOS 16:
    //   0x4928 _$s7FailureScITl
    //   0x4930 _$s7FailureSciTl
    //   0x4938 _$sScF7enqueueyys11ExecutorJobVnFTq
    //   0x4940 _$sScF7enqueueyys3JobVnFTq
    //   0x4958 _$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTq
    uint64_t targets[5] = {
        conc + 0x4928ULL,
        conc + 0x4930ULL,
        conc + 0x4938ULL,
        conc + 0x4940ULL,
        conc + 0x4958ULL,
    };

    const struct mach_header_64 *h = (const struct mach_header_64 *)mh;
    const uint8_t *p = (const uint8_t *)(h + 1);
    uint64_t proto_addr = 0, proto_sz = 0;
    uint64_t slide = (uint64_t)mh - 0x100000000ULL;
    for (uint32_t i = 0; i < h->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)p;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *sg = (const struct segment_command_64 *)p;
            const struct section_64 *sec = (const struct section_64 *)(sg + 1);
            for (uint32_t j = 0; j < sg->nsects; j++) {
                if (strncmp(sec[j].sectname, "__swift5_proto", 16) == 0) {
                    proto_addr = sec[j].addr + slide;
                    proto_sz = sec[j].size;
                }
            }
        }
        p += lc->cmdsize;
    }
    if (!proto_addr || !proto_sz) return;

    int patched = 0;
    // Also scan directly around both generic witness tables (0x3ceb664 and 0x3d3586c)
    // and match ANY descriptor inside libConc_orig.dylib stub range [0x4928, 0x4a50].
    uint64_t stub_lo = conc + 0x4928ULL;
    uint64_t stub_hi = conc + 0x4a50ULL;
    uint64_t gwts[2] = { mh + 0x3ceb664ULL, mh + 0x3d3586cULL };
    for (int gi = 0; gi < 2; gi++) {
        uint64_t gwt = gwts[gi];
        for (int64_t d = -0x400; d <= 0x400; d += 4) {
            uint64_t slot = (uint64_t)((int64_t)gwt + d);
            int32_t rel = *(int32_t *)slot;
            uint64_t req = (uint64_t)((int64_t)slot + rel);
            uint64_t resolved = req;
            if (req & 1) {
                uint64_t ptr = req & ~1ULL;
                vm_size_t got = 0;
                uint64_t val = 0;
                if (vm_read_overwrite(mach_task_self(), (vm_address_t)ptr, 8, (vm_address_t)&val, &got) == KERN_SUCCESS && got == 8) {
                    resolved = val;
                }
            }
            if (resolved >= stub_lo && resolved <= stub_hi) {
                fprintf(stderr, "FIXTQ2 DIRECT gwt[%d] slot=0x%llx (%+lld) resolved=conc+0x%llx\n",
                        gi, (unsigned long long)slot, (long long)d,
                        (unsigned long long)(resolved - conc));
                vm_address_t pg = (vm_address_t)(slot & ~(uint64_t)0x3fff);
                if (vm_protect(mach_task_self(), pg, 0x4000, FALSE,
                               VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) == KERN_SUCCESS) {
                    *(int32_t *)slot = 0;
                    *(int32_t *)(slot + 4) = 0;
                    patched++;
                }
            }
        }
    }
    for (uint64_t off = 0; off + 4 <= proto_sz; off += 4) {
        uint64_t slot = proto_addr + off;
        int32_t rel = *(int32_t *)slot;
        uint64_t desc = (uint64_t)((int64_t)slot + rel);
        if (desc < mh || desc > mh + 0x10000000ULL) continue;
        uint32_t flags = *(uint32_t *)(desc + 12);
        if (!(flags & 0x20000)) continue; // HasResilientWitnesses
        uint32_t num_rw = *(uint32_t *)(desc + 16);
        uint64_t rw_base = desc + 20;
        if (flags & 0x10000) {
            num_rw = *(uint32_t *)(desc + 20);
            rw_base = desc + 24;
        }
        if (num_rw == 0 || num_rw > 64) continue;
        for (uint32_t k = 0; k < num_rw; k++) {
            uint64_t rw = rw_base + (uint64_t)k * 8;
            int32_t req_rel = *(int32_t *)rw;
            uint64_t req = (uint64_t)((int64_t)rw + req_rel);
            uint64_t resolved = (req & 1) ? *(uint64_t *)(req & ~1ULL) : req;
            for (int ti = 0; ti < 5; ti++) {
                if (resolved == targets[ti]) {
                    vm_address_t pg = (vm_address_t)(rw & ~(uint64_t)0x3fff);
                    if (vm_protect(mach_task_self(), pg, 0x4000, FALSE,
                                   VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) == KERN_SUCCESS) {
                        *(int32_t *)rw = 0;
                        *(int32_t *)(rw + 4) = 0;
                        patched++;
                        fprintf(stderr, "FIXTQ2 HIT desc=0x%llx w[%u/%u] target=%d\n",
                                (unsigned long long)desc, k, num_rw, ti);
                    }
                    break;
                }
            }
        }
    }
    fprintf(stderr, "FIXTQ2 done: patched=%d (conc=0x%llx)\n", patched, (unsigned long long)conc);
}
