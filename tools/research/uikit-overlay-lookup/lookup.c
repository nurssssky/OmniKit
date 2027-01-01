/* Query one system provider in this disposable process. With no arguments
 * retain the original libswiftUIKit overlay check. */
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

static const char *providers[] = {
    "/usr/lib/swift/libswiftUIKit.dylib",
    "/usr/lib/swift/libswiftCore.dylib",
    "/usr/lib/swift/libswift_Concurrency.dylib",
    "/System/Library/Frameworks/Foundation.framework/Foundation",
    "/System/Library/Frameworks/UIKit.framework/UIKit",
    "/System/Library/Frameworks/SwiftUI.framework/SwiftUI",
};

int main(int argc, char **argv) {
    const char *name = argc == 1 ? "libswiftUIKit.dylib" : argv[1];
    const char *path = NULL;
    for (size_t i = 0; i < sizeof providers / sizeof *providers; i++) {
        if (!strcmp(strrchr(providers[i], '/') + 1, name)) path = providers[i];
    }
    if (argc > 2 || !path) return 2;
    void *handle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!handle) {
        fprintf(stderr, "dlopen %s: %s\n", name, dlerror());
        return 1;
    }
    char line[4096];
    int total = 0, found = 0;
    while (fgets(line, sizeof line, stdin)) {
        size_t n = strlen(line);
        if (n == sizeof line - 1 && line[n - 1] != '\n') return 3;
        while (n && (line[n - 1] == '\n' || line[n - 1] == '\r')) line[--n] = 0;
        if (!n) continue;
        total++;
        void *sym = dlsym(handle, line);
        if (sym) found++;
        printf("%s %s\n", sym ? "FOUND" : "NOT FOUND", line);
    }
    if (ferror(stdin)) return 4;
    printf("SUMMARY %d/%d found in %s\n", found, total, name);
    return 0;
}
