import OmniKitRangeSetTypes

public enum TextSelectionAffinity: Hashable, Sendable {
    case automatic
    case downstream
    case upstream
}

// Original value-only implementation. No interaction with SwiftUI text
// field storage, selection UI, or UIKit state. The RangeSet dependency
// represents the repository's existing separately gated implementation.
public struct TextSelection: Hashable {
    public enum Indices: Hashable {
        case selection(Range<String.Index>)
        case multiSelection(RangeSet<String.Index>)

        public static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case (.selection(let left), .selection(let right)):
                return left == right
            case (.multiSelection(let left), .multiSelection(let right)):
                // Compare normalized ranges rather than adding a dependency
                // on a RangeSet equality symbol not in the existing gate.
                return left.ranges.elementsEqual(right.ranges)
            default:
                return false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .selection(let range):
                hasher.combine(0 as UInt8)
                hasher.combine(range)
            case .multiSelection(let ranges):
                hasher.combine(1 as UInt8)
                for range in ranges.ranges {
                    hasher.combine(range)
                }
            }
        }
    }

    private let storedIndices: Indices
    // A standalone value has no editor context from which to resolve
    // directional affinity. Keep the public automatic strategy explicit.
    public var affinity: TextSelectionAffinity { .automatic }
    public var indices: Indices { storedIndices }

    public var isInsertion: Bool {
        if case .selection(let range) = storedIndices { return range.isEmpty }
        return false
    }

    public init(insertionPoint: String.Index) {
        storedIndices = .selection(insertionPoint..<insertionPoint)
    }

    public init(range: Range<String.Index>) {
        storedIndices = .selection(range)
    }

    public init(ranges: RangeSet<String.Index>) {
        storedIndices = .multiSelection(ranges)
    }
}
