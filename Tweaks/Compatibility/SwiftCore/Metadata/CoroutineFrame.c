#include <stddef.h>
#include <stdlib.h>

// Swift 6.4 uses malloc even for empty frames. The caller releases with free.
void *swift_coroFrameAlloc(size_t size) {
    return malloc(size == 0 ? 1 : size);
}
