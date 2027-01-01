import CoreText
import Foundation
import UIKit
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public protocol TextAttribute: Hashable {}

private let markerKey = "com.nurssssky.omnikit.textAttribute" as CFString
private let joiner = "\u{2060}"

// SwiftUI 16 drops unknown AttributedString keys when it resolves Text.
// A zero-width boundary with its own font descriptor survives concatenation,
// localization and font changes. Strip the boundaries before shaping. The
// text owns its attributes, with no global registry or reserved scalar IDs.
private final class AttributeBoundary: NSObject {
    let type: ObjectIdentifier
    let value: AnyHashable
    let opening: Bool

    init<T: TextAttribute>(_ value: T, opening: Bool) {
        type = ObjectIdentifier(T.self)
        self.value = AnyHashable(value)
        self.opening = opening
    }

    override func isEqual(_ other: Any?) -> Bool {
        guard let other = other as? AttributeBoundary else { return false }
        return type == other.type && opening == other.opening && value == other.value
    }

    override var hash: Int { type.hashValue ^ value.hashValue ^ opening.hashValue }

    var marker: Text {
        let attributes: [CFString: Any] = [kCTFontNameAttribute: "Helvetica", markerKey: self]
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        let font: [CFString: Any] = [kCTFontNameAttribute: "Helvetica", kCTFontCascadeListAttribute: [descriptor]]
        let base = CTFontDescriptorCreateWithAttributes(font as CFDictionary)
        return Text(verbatim: joiner).font(Font(CTFontCreateWithFontDescriptor(base, 1, nil)))
    }

    static func read(from font: UIFont) -> AttributeBoundary? {
        guard let cascade = CTFontCopyAttribute(font, kCTFontCascadeListAttribute) as? [UIFontDescriptor],
              let descriptor = cascade.first else { return nil }
        return CTFontDescriptorCopyAttribute(descriptor, markerKey) as? AttributeBoundary
    }
}

public extension Text {
    func customAttribute<T: TextAttribute>(_ value: T) -> Text {
        AttributeBoundary(value, opening: true).marker + self + AttributeBoundary(value, opening: false).marker
    }
}

final class TextRunAttributes: NSObject, NSCopying {
    static let key = NSAttributedString.Key("com.nurssssky.omnikit.runAttributes")
    let values: [ObjectIdentifier: AnyHashable]

    init(_ values: [ObjectIdentifier: AnyHashable]) { self.values = values }
    func copy(with zone: NSZone? = nil) -> Any { self }
    override var hash: Int { values.hashValue }
    override func isEqual(_ other: Any?) -> Bool { (other as? TextRunAttributes)?.values == values }

    static func resolve(_ source: NSAttributedString) -> NSAttributedString {
        guard source.string.contains(joiner) else { return source }
        let output = NSMutableAttributedString(string: "")
        var stack: [ObjectIdentifier: [AnyHashable]] = [:]
        source.enumerateAttributes(in: NSRange(location: 0, length: source.length)) { attributes, range, _ in
            let part = source.attributedSubstring(from: range)
            if let font = attributes[.font] as? UIFont, let boundary = AttributeBoundary.read(from: font),
               part.string.allSatisfy({ $0 == "\u{2060}" }) {
                for _ in 0..<range.length {
                    if boundary.opening {
                        stack[boundary.type, default: []].append(boundary.value)
                    } else {
                        _ = stack[boundary.type]?.popLast()
                        if stack[boundary.type]?.isEmpty == true { stack.removeValue(forKey: boundary.type) }
                    }
                }
            } else {
                let start = output.length
                output.append(part)
                if !stack.isEmpty {
                    let values = TextRunAttributes(stack.compactMapValues { $0.last })
                    output.addAttribute(key, value: values, range: NSRange(location: start, length: range.length))
                }
            }
        }
        return output
    }
}
