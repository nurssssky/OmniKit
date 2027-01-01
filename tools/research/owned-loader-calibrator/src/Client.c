#include <unistd.h>

extern int omni_owner_loader_7cb3a1de_required(void);
/* A strong non-lazy address relocation is required before constructor/main.
 * The volatile pointer prevents the compiler reducing the test to a constant
 * or just a lazily resolved call. The build inspects the actual bind table. */
static int (*volatile required_fn)(void) = omni_owner_loader_7cb3a1de_required;

__attribute__((constructor))
static void verify_before_main(void) {
    static const char pass[] = "OWNED_LOADER_CALIBRATOR_CONSTRUCTOR_PASS value=7321\n";
    if (required_fn() != 7321) _exit(70);
    if (write(STDOUT_FILENO, pass, sizeof(pass) - 1) != sizeof(pass) - 1) _exit(71);
}

int main(void) {
    static const char pass[] = "OWNED_LOADER_CALIBRATOR_MAIN_PASS value=7321\n";
    if (required_fn() != 7321) return 72;
    if (write(STDOUT_FILENO, pass, sizeof(pass) - 1) != sizeof(pass) - 1) return 73;
    return 0;
}
