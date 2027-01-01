import Foundation

// Track only the value that this marker wrote. A different native value is
// an external assignment and becomes the baseline if a later layout writes
// again; an equal desired/native size requires no owned edit.
struct PreferredPresentationSizeOwnership {
    private var original: CGSize?
    private var written: CGSize?

    mutating func assignment(current: CGSize, desired: CGSize) -> CGSize? {
        if let written, current != written {
            original = nil
            self.written = nil
        }
        guard current != desired else { return nil }
        if original == nil { original = current }
        written = desired
        return desired
    }

    mutating func restoration(current: CGSize?) -> CGSize? {
        let result = written != nil && current == written ? original : nil
        original = nil
        written = nil
        return result
    }
}
