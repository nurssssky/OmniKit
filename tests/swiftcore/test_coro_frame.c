#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern void *swift_coroFrameAlloc(size_t size);

int main(void) {
    void *empty = swift_coroFrameAlloc(0);
    assert(empty != NULL);
    free(empty);

    size_t n = 40; // Exact size requested at Claude crash offset 0x3145f34
    unsigned char *frame = (unsigned char *)swift_coroFrameAlloc(n);
    assert(frame != NULL);
    memset(frame, 0xA5, n);
    for (size_t i = 0; i < n; i++) {
        assert(frame[i] == 0xA5);
    }
    free(frame);

    printf("CORO_FRAME_ALLOC_PASS size0=ok size40=ok\n");
    return 0;
}
