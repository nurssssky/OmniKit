.text
.align 2
.globl _$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTj
_$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTj:
    // Entry (Swift 6 AsyncIteratorProtocol.next(isolation:) Tj):
    //   x0  = indirect return buffer (Element?)
    //   x1  = isolation object
    //   x2  = isolation witness table
    //   x3  = generic requirement PWT (not AsyncIteratorProtocol for AsyncMapSequence.Iterator)
    //   x4  = Self metadata
    //   x20 = inout self
    //   x21 = error
    //   x22 = AsyncContext
    stp x29, x30, [sp, #-0x30]!
    mov x29, sp
    stp x0, x4, [sp, #0x10]
    str x22, [sp, #0x20]

    // Look up the real AsyncIteratorProtocol witness table for Self (x4).
    mov x0, x4
    adrp x1, _$sScIMp@GOTPAGE
    ldr  x1, [x1, _$sScIMp@GOTPAGEOFF]
    bl _swift_conformsToProtocol

    // Forward to iOS 16 AsyncIteratorProtocol.next() Tj:
    //   x0 = return buffer, x1 = Self metadata, x2 = AsyncIteratorProtocol PWT
    mov x2, x0
    ldp x0, x1, [sp, #0x10]
    ldr x22, [sp, #0x20]
    ldp x29, x30, [sp], #0x30
    cbz x2, L_no_conformance
    b _$sScI4next7ElementQzSgyYaKFTj

L_no_conformance:
    // If no conformance exists, return cleanly without jumping to garbage.
    mov x21, xzr
    ldr x8, [x22, #0x8]
    br  x8
