import CoreText
import Foundation
import UIKit
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

// Compile this direct test in the same module as the TextRendering provider.
// It isolates the classifier from SwiftUI's private measured Text payload.
// Running it requires an explicitly authorized iOS fixture; cross-compilation
// is not evidence that these assertions executed.
@MainActor
func verifyAttachmentClassifier() {
    precondition(TextTypesetter.supportsGlyphDrawing(NSAttributedString(string: "")))
    precondition(TextTypesetter.supportsGlyphDrawing(NSAttributedString(string: "ordinary text e\u{301} שלום 🙂")))
    // A user-supplied literal replacement character without a reserved
    // attachment attribute is still ordinary input, not a detected object.
    precondition(TextTypesetter.supportsGlyphDrawing(NSAttributedString(string: "A\u{FFFC}B")))

    let ordinaryStyled = NSAttributedString(string: "A", attributes: [
        .font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.red,
    ])
    precondition(TextTypesetter.supportsGlyphDrawing(ordinaryStyled))

    let range = NSRange(location: 1, length: 1)
    let attachmentText = NSMutableAttributedString(string: "A\u{FFFC}B")
    attachmentText.addAttribute(.attachment, value: NSTextAttachment(), range: range)
    precondition(!TextTypesetter.supportsGlyphDrawing(attachmentText))

    var callbacks = CTRunDelegateCallbacks(
        version: kCTRunDelegateCurrentVersion,
        dealloc: { _ in },
        getAscent: { _ in 12 },
        getDescent: { _ in 3 },
        getWidth: { _ in 18 }
    )
    let delegate = CTRunDelegateCreate(&callbacks, nil)!
    let delegateText = NSMutableAttributedString(string: "A\u{FFFC}B")
    let key = NSAttributedString.Key(kCTRunDelegateAttributeName as String)
    delegateText.addAttribute(key, value: delegate, range: range)
    precondition(!TextTypesetter.supportsGlyphDrawing(delegateText))
    delegateText.removeAttribute(key, range: range)
    precondition(TextTypesetter.supportsGlyphDrawing(delegateText))
    print("SWIFTUI_TEXT_ATTACHMENT_CLASSIFIER_PASS empty=ordinary literal=ordinary style=ordinary attachment=fallback delegate=fallback")
}
