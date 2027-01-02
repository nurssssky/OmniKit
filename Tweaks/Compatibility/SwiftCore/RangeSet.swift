// Pure Swift 5.8 implementation of resilient `Swift.RangeSet<Bound>` and
// `Swift.RangeSet<Bound>.Ranges` matching the iOS 18+ stdlib ABI entry points
// imported by Claude.

public struct RangeSet<Bound: Comparable> {
    @usableFromInline
    internal var _ranges: Ranges

    public var ranges: Ranges { _ranges }

    public init() {
        self._ranges = Ranges()
    }

    public init(_ range: Range<Bound>) {
        self._ranges = range.isEmpty ? Ranges() : Ranges(_range: range)
    }

    public init<S: Sequence>(_ ranges: S) where S.Element == Range<Bound> {
        self._ranges = Ranges(_unorderedRanges: Array(ranges))
    }

    @usableFromInline
    internal init(_ranges: Ranges) {
        self._ranges = _ranges
    }

    public var isEmpty: Bool {
        _ranges._storage.isEmpty
    }

    public func contains(_ value: Bound) -> Bool {
        _ranges._contains(value)
    }

    public mutating func insert(contentsOf range: Range<Bound>) {
        if range.isEmpty { return }
        _ranges._insert(contentsOf: range)
    }

    public mutating func remove(contentsOf range: Range<Bound>) {
        if range.isEmpty { return }
        _ranges._remove(contentsOf: range)
    }

    public mutating func formUnion(_ other: __owned RangeSet<Bound>) {
        let left = _ranges._storage
        let right = other._ranges._storage
        guard !right.isEmpty else { return }
        guard !left.isEmpty else {
            _ranges = other._ranges
            return
        }

        // Both inputs are already normalized. Merge the ordered lists
        // once, folding overlaps and touching ranges as they arrive.
        var merged = ContiguousArray<Range<Bound>>()
        var i = 0
        var j = 0
        while i < left.count || j < right.count {
            let next: Range<Bound>
            if j == right.count || (i < left.count && left[i].lowerBound <= right[j].lowerBound) {
                next = left[i]
                i += 1
            } else {
                next = right[j]
                j += 1
            }

            if let last = merged.last, next.lowerBound <= last.upperBound {
                if next.upperBound > last.upperBound {
                    merged[merged.count - 1] = last.lowerBound..<next.upperBound
                }
            } else {
                merged.append(next)
            }
        }
        _ranges._storage = merged
    }

    public __consuming func subtracting(_ other: RangeSet<Bound>) -> RangeSet<Bound> {
        let left = _ranges._storage
        let cuts = other._ranges._storage
        guard !left.isEmpty, !cuts.isEmpty else { return self }
        // The entire cut list is outside the source bounds. Reuse the
        // original storage; touching half-open endpoints cannot remove values.
        if cuts[cuts.count - 1].upperBound <= left[0].lowerBound ||
            left[left.count - 1].upperBound <= cuts[0].lowerBound {
            return self
        }

        var result = RangeSet()
        var j = 0
        for range in left {
            var start = range.lowerBound
            // Both lists are normalized. Never revisit an exhausted cut;
            // keep a cut that reaches past this range for the next one.
            if j < cuts.count && cuts[j].upperBound <= start {
                // A tiny source range may follow a long run of irrelevant
                // cuts. Probe the next cut first (the dense case), then
                // grow the probe distance geometrically until the first
                // live upper endpoint is bracketed.
                j += 1
                var high = cuts.count
                var step = 1
                while j < high {
                    let probe = j + Swift.min(step, high - j) - 1
                    if cuts[probe].upperBound <= start {
                        j = probe + 1
                        let remaining = high - j
                        step = step > remaining / 2 ? remaining : step * 2
                    } else {
                        high = probe
                        break
                    }
                }
                while j < high {
                    let mid = j + (high - j) / 2
                    if cuts[mid].upperBound <= start {
                        j = mid + 1
                    } else {
                        high = mid
                    }
                }
            }
            while j < cuts.count && cuts[j].lowerBound < range.upperBound {
                let cut = cuts[j]
                if start < cut.lowerBound {
                    result._ranges._storage.append(start..<cut.lowerBound)
                }
                if cut.upperBound >= range.upperBound {
                    start = range.upperBound
                    break
                }
                start = cut.upperBound
                j += 1
            }
            if start < range.upperBound {
                result._ranges._storage.append(start..<range.upperBound)
            }
        }
        return result
    }

    public func isSubset(of other: RangeSet<Bound>) -> Bool {
        var otherIndex = 0
        let otherStorage = other._ranges._storage
        let count = otherStorage.count
        for range in _ranges._storage {
            guard otherIndex < count else { return false }
            if otherStorage[otherIndex].upperBound < range.upperBound {
                // The next capable range may be adjacent (dense subsets)
                // or thousands of ranges away (sparse subsets). Start by
                // probing the next range, then gallop until the monotonic
                // upper endpoints bracket the first possible container.
                var low = otherIndex + 1
                var high = count
                var step = 1
                while low < high {
                    let probe = low + Swift.min(step, high - low) - 1
                    if otherStorage[probe].upperBound < range.upperBound {
                        low = probe + 1
                        let remaining = high - low
                        // Cap before doubling to avoid overflow.
                        step = step > remaining / 2 ? remaining : step * 2
                    } else {
                        high = probe
                        break
                    }
                }
                while low < high {
                    let mid = low + (high - low) / 2
                    if otherStorage[mid].upperBound < range.upperBound {
                        low = mid + 1
                    } else {
                        high = mid
                    }
                }
                otherIndex = low
            }
            // Its upper endpoint is already known to be large enough.
            // If its lower endpoint is too late, no later range can contain
            // this one. Keep the candidate for the next left range as well.
            guard otherIndex < count,
                  otherStorage[otherIndex].lowerBound <= range.lowerBound else {
                return false
            }
        }
        return true
    }

    public struct Ranges {
        @usableFromInline
        internal var _storage: ContiguousArray<Range<Bound>>

        @usableFromInline
        internal init() {
            self._storage = []
        }

        @usableFromInline
        internal init(_range: Range<Bound>) {
            self._storage = _range.isEmpty ? [] : [_range]
        }

        @usableFromInline
        internal init(_ranges: [Range<Bound>]) {
            self._storage = ContiguousArray(_ranges)
        }

        @usableFromInline
        internal init(_unorderedRanges: [Range<Bound>]) {
            self._storage = []
            // Most selections arrive in order. Don't copy them just to sort;
            // empty ranges neither break the order nor belong in a sort.
            var ordered = _unorderedRanges
            var previous: Bound?
            for range in _unorderedRanges where !range.isEmpty {
                if let previous, range.lowerBound < previous {
                    ordered = _unorderedRanges.filter { !$0.isEmpty }
                    ordered.sort { $0.lowerBound < $1.lowerBound }
                    break
                }
                previous = range.lowerBound
            }
            guard previous != nil else { return }

            for range in ordered where !range.isEmpty {
                if let last = _storage.last, range.lowerBound <= last.upperBound {
                    if last.upperBound < range.upperBound {
                        _storage[_storage.count - 1] = last.lowerBound..<range.upperBound
                    }
                } else {
                    _storage.append(range)
                }
            }
        }

        @usableFromInline
        internal func _contains(_ bound: Bound) -> Bool {
            var low = 0
            var high = _storage.count
            while low < high {
                let mid = low + (high - low) / 2
                let current = _storage[mid]
                if bound < current.lowerBound {
                    high = mid
                } else if bound >= current.upperBound {
                    low = mid + 1
                } else {
                    return true
                }
            }
            return false
        }

        @usableFromInline
        internal func _indicesOfRange(_ range: Range<Bound>, includeAdjacent: Bool = true) -> Range<Int> {
            let count = _storage.count
            guard let last = _storage.last else { return 0..<0 }
            // Ordered appends (or no-op removals past the tail) are common.
            if includeAdjacent ? last.upperBound < range.lowerBound : last.upperBound <= range.lowerBound {
                return count..<count
            }

            // Normalization orders both the lower and upper endpoints. Find
            // the first range not strictly before the edit and the first one
            // after it. Insertion coalesces touching ranges; removal does not.
            var low = 0
            var high = count
            while low < high {
                let mid = low + (high - low) / 2
                let upper = _storage[mid].upperBound
                if includeAdjacent ? upper < range.lowerBound : upper <= range.lowerBound {
                    low = mid + 1
                } else {
                    high = mid
                }
            }
            let start = low
            high = count
            while low < high {
                let mid = low + (high - low) / 2
                let lower = _storage[mid].lowerBound
                if includeAdjacent ? lower <= range.upperBound : lower < range.upperBound {
                    low = mid + 1
                } else {
                    high = mid
                }
            }
            return start..<low
        }

        @usableFromInline
        @discardableResult
        internal mutating func _insert(contentsOf range: Range<Bound>) -> Bool {
            guard !range.isEmpty else { return false }
            let overlap = _indicesOfRange(range, includeAdjacent: true)
            if overlap.isEmpty {
                _storage.insert(range, at: overlap.lowerBound)
                return true
            }
            let first = _storage[overlap.lowerBound]
            let last = _storage[overlap.upperBound - 1]
            let mergedLower = Swift.min(first.lowerBound, range.lowerBound)
            let mergedUpper = Swift.max(last.upperBound, range.upperBound)
            if overlap.count == 1 && first.lowerBound == mergedLower && first.upperBound == mergedUpper {
                return false
            }
            _storage.replaceSubrange(overlap, with: CollectionOfOne(mergedLower..<mergedUpper))
            return true
        }

        @usableFromInline
        internal mutating func _remove(contentsOf range: Range<Bound>) {
            guard !range.isEmpty else { return }
            let overlap = _indicesOfRange(range, includeAdjacent: false)
            guard !overlap.isEmpty else { return }
            var replacement: [Range<Bound>] = []
            let first = _storage[overlap.lowerBound]
            if first.lowerBound < range.lowerBound {
                replacement.append(first.lowerBound..<range.lowerBound)
            }
            let last = _storage[overlap.upperBound - 1]
            if range.upperBound < last.upperBound {
                replacement.append(range.upperBound..<last.upperBound)
            }
            _storage.replaceSubrange(overlap, with: replacement)
        }
    }
}

extension RangeSet.Ranges: Sequence {
    public typealias Element = Range<Bound>
    public typealias Iterator = IndexingIterator<RangeSet<Bound>.Ranges>
}

extension RangeSet.Ranges: Collection {
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias SubSequence = Slice<RangeSet<Bound>.Ranges>

    public var startIndex: Int { 0 }
    public var endIndex: Int { _storage.count }
    public var count: Int { _storage.count }

    public subscript(i: Int) -> Range<Bound> {
        _storage[i]
    }
}

extension RangeSet.Ranges: RandomAccessCollection {}
extension RangeSet.Ranges: Equatable {}
extension RangeSet: Equatable {}
