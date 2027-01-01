#include <dlfcn.h>
#include <stdio.h>

int main(void) {
    const struct { const char *library; const char *symbol; } imports[] = {
#define DARWIN_IMPORT(library, symbol) {#library, symbol},
#include "imports.def"
#undef DARWIN_IMPORT
    };
    void *darwin = dlopen("/usr/lib/swift/libswiftDarwin.dylib", RTLD_NOW);
    if (!darwin) { fprintf(stderr, "Darwin load failed: %s\n", dlerror()); return 1; }
    for (unsigned i = 0; i < sizeof(imports) / sizeof(imports[0]); ++i) {
        char path[256];
        snprintf(path, sizeof(path), "/var/jb/tmp/omnikit-swift-reexports/libswift_%s.dylib", imports[i].library);
        void *shim = dlopen(path, RTLD_NOW);
        if (!shim) { fprintf(stderr, "Shim load failed: %s\n", dlerror()); return 1; }
        void *expected = dlsym(darwin, imports[i].symbol);
        void *actual = dlsym(shim, imports[i].symbol);
        if (!expected || expected != actual) { fprintf(stderr, "Export mismatch: %s\n", imports[i].symbol); return 1; }
        dlclose(shim);
    }
    puts("PASS: six Swift exports resolve to the original libswiftDarwin addresses");
    return 0;
}
