import CoreText
import Foundation
import UIKit
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

private struct DirectTag: TextAttribute { let value: Int }
private struct DirectDetail: TextAttribute { let value: String }

// Compile alongside the provider for access to its internal Run initializer
// and TextRunAttributes box. Run on an explicitly authorized iOS fixture.
// The following assertions are not executed by cross-compilation.
@MainActor
func verifyRunSliceAndAttributeInvariants() {
    func run(_ value: String) -> Text.Layout.Run {
        let attributed = NSAttributedString(string: value, attributes: [
            .font: UIFont.monospacedSystemFont(ofSize: 20, weight: .regular)
        ])
        let line = CTLineCreateWithAttributedString(attributed)
        let glyphs = (CTLineGetGlyphRuns(line) as! [CTRun]).first!
        return Text.Layout.Run(glyphs: glyphs, text: attributed,
                               characterIndexOffset: 0, origin: .zero)
    }

    let long = run("ABCD")
    let short = run("E")
    precondition(long.count >= 4 && short.count == 1)
    var invalid = long[long.indices]
    invalid.indices = (long.endIndex + 1)..<(long.endIndex + 3)
    let empty = long[long.endIndex..<long.endIndex]
    precondition(invalid.indices == empty.indices)
    precondition(invalid.isEmpty && invalid.count == 0 && Array(invalid).isEmpty)
    precondition(invalid.characterIndices.isEmpty && invalid.typographicBounds.width == 0)
    precondition(invalid == empty)

    var partial = long[long.indices]
    partial.indices = -2..<2
    precondition(partial.indices == 0..<2 && partial.count == 2)
    precondition(partial.characterIndices == Array(long.characterIndices.prefix(2)))
    partial.run = short
    precondition(partial.indices == 0..<1 && partial.count == 1)
    precondition(partial.characterIndices == short.characterIndices)

    var pastShort = long[(long.endIndex - 1)..<long.endIndex]
    pastShort.run = short
    precondition(pastShort.indices == short.endIndex..<short.endIndex)
    precondition(pastShort.isEmpty && Array(pastShort).isEmpty)
    precondition(pastShort.characterIndices.isEmpty)

    // Equal value boxes must compare equally even when separate instances,
    // while attribute-only changes must compare differently. A copied box
    // remains the same immutable object, allowing safe reuse between style runs.
    let tag = ObjectIdentifier(DirectTag.self)
    let detail = ObjectIdentifier(DirectDetail.self)
    func box(_ value: Int) -> TextRunAttributes {
        TextRunAttributes([tag: AnyHashable(DirectTag(value: value)),
                           detail: AnyHashable(DirectDetail(value: "inner"))])
    }
    let first = box(1), same = box(1), changed = box(2)
    precondition(first !== same && first.isEqual(same) && first.hash == same.hash)
    precondition(!first.isEqual(changed))
    precondition((first.copy(with: nil) as? TextRunAttributes) === first)
    func attributed(_ info: TextRunAttributes) -> NSAttributedString {
        NSAttributedString(string: "AB", attributes: [TextRunAttributes.key: info])
    }
    let firstAttributed = attributed(first)
    precondition(firstAttributed.isEqual(to: attributed(same)))
    precondition(!firstAttributed.isEqual(to: attributed(changed)))

    // Both placements use the same real Core Text glyphs. Once their public
    // origins match, equality must not depend on the original placement.
    let ctLine = CTLineCreateWithAttributedString(long.text)
    let ctRuns = CTLineGetGlyphRuns(ctLine) as! [CTRun]
    func placed(_ origin: CGPoint) -> Text.Layout.Line {
        .init(line: ctLine, runs: ctRuns.map {
            .init(glyphs: $0, text: long.text, characterIndexOffset: 0, origin: origin)
        }, origin: origin)
    }
    let reference = placed(.init(x: 20, y: 30))
    var moved = placed(.zero)
    precondition(moved != reference)
    moved.origin = reference.origin
    precondition(moved.elementsEqual(reference) && moved == reference)
    print("SWIFTUI_TEXT_INVARIANTS_PASS slice=clamped replacement=clamped empty=consistent equality=value identity=immutable")
}
