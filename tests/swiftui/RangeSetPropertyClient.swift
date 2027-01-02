import OmniKitRangeSetTypes
import OmniKitTextSelectionTypes

// Independent bit masks model membership in a fixed six-element universe.
// They do not use the range-merging algorithm under test.
private var checks: Int = 0

@inline(never)
private func check(_ condition: @autoclosure () -> Bool, _ info: @autoclosure () -> String) {
    checks += 1
    if !condition() { fatalError("Check \(checks) failed: \(info())") }
}

private func represent(_ mask: Int, width: Int) -> [Range<Int>] {
    var runs: [Range<Int>] = []
    var i = 0
    while i < width {
        if mask & (1 << i) == 0 { i += 1; continue }
        let start = i
        while i < width, mask & (1 << i) != 0 { i += 1 }
        runs.append(start..<i)
    }
    return runs
}
private func rangesMask(_ ranges: [Range<Int>]) -> Int {
    var bits = 0
    for range in ranges {
        for i in range { bits |= 1 << i }
    }
    return bits
}
private func halfOpen(_ mask: Int, width: Int) -> OmniKitRangeSetTypes.RangeSet<Int> {
    let split = (0..<width).filter { mask & (1 << $0) != 0 }.reversed().map { $0..<($0+1) }
    return OmniKitRangeSetTypes.RangeSet(split + [0..<0, width..<width])
}
private func validate(_ set: OmniKitRangeSetTypes.RangeSet<Int>, _ mask: Int, width: Int, _ info: String) {
    let expected = represent(mask, width: width)
    let actual = set.ranges
    check(Array(actual) == expected, "\(info) normalization")
    check(set.isEmpty == (mask == 0), "\(info) emptiness")
    check(actual.startIndex == 0 && actual.endIndex == expected.count && actual.count == expected.count, "\(info) collection bounds")
    check(actual.distance(from: actual.startIndex, to: actual.endIndex) == actual.count, "\(info) distance")
    check(Array(actual.reversed()) == Array(expected.reversed()), "\(info) reverse")
    if !actual.isEmpty {
        for i in actual.indices {
            check(actual[actual.index(actual.startIndex, offsetBy: i)] == expected[i], "\(info) index \(i)")
        }
        check(Array(actual[actual.startIndex..<actual.endIndex]) == expected, "\(info) slice")
    }
    for i in 0..<width { check(set.contains(i) == (mask & 1 << i != 0), "\(info) contains \(i)") }
    check(!set.contains(-1) && !set.contains(width), "\(info) outside bounds")
}

private struct Counted: Comparable {
    static var comparisons = 0
    let value: Int
    static func < (lhs: Self, rhs: Self) -> Bool { comparisons += 1; return lhs.value < rhs.value }
    static func == (lhs: Self, rhs: Self) -> Bool { comparisons += 1; return lhs.value == rhs.value }
}
private func countRange(_ value: Int) -> Range<Counted> { Counted(value: value)..<Counted(value: value + 1) }

@main
struct RangeSetPropertyClient {
    static func main() {
        let w = 6, n = 1 << 6, all = (1 << 6) - 1
        let integerSets = (0..<n).map { halfOpen($0, width: w) }
        let possible = (0...w).flatMap { l in (l...w).map { l..<$0 } }

        // Every normalized set on a six-element universe and every half-open interval.
        for (mask, base) in integerSets.enumerated() {
            validate(base, mask, width: w, "base \(mask)")
            for r in possible {
                let rMask = rangesMask([r])
                let saved = base.ranges
                var inserted = base
                inserted.insert(contentsOf: r)
                validate(inserted, mask | rMask, width: w, "insert \(mask) \(r)")
                var removed = base
                removed.remove(contentsOf: r)
                validate(removed, mask & ~rMask, width: w, "remove \(mask) \(r)")
                check(Array(saved) == represent(mask, width: w), "copy of original ranges")
            }
            // Every pair of normalized sets, independent bit-mask oracle; intersection expressed via supported subtraction API.
            for (otherMask, other) in integerSets.enumerated() {
                var union = base
                union.formUnion(other)
                validate(union, mask | otherMask, width: w, "union \(mask) \(otherMask)")
                let subtract = base.subtracting(other)
                validate(subtract, mask & ~otherMask, width: w, "subtract \(mask) \(otherMask)")
                let intersection = base.subtracting(subtract)
                validate(intersection, mask & otherMask, width: w, "intersection via subtract \(mask) \(otherMask)")
                check(base.isSubset(of: other) == (mask & otherMask == mask), "subset \(mask) \(otherMask)")
                check((base == other) == (mask == otherMask), "equal \(mask) \(otherMask)")
                check((base.ranges == other.ranges) == (mask == otherMask), "ranges equal \(mask) \(otherMask)")
            }
        }

        // Exhaust all triples of intervals including reversed order, overlaps, adjacency and empties.
        for a in possible { for b in possible { for c in possible {
            let inputs = [a, b, c]
            let mask = rangesMask(inputs) & all
            validate(OmniKitRangeSetTypes.RangeSet(inputs), mask, width: w, "three interval normalize")
            check(OmniKitRangeSetTypes.RangeSet(inputs) == OmniKitRangeSetTypes.RangeSet(inputs.reversed()), "triple order equality")
        } } }

        // Same discrete algebra on real string grapheme boundaries with non-ASCII and extended graphemes.
        let text = "a👩🏽‍🚀e\u{301}ב🇪🇪z"
        let ix: [String.Index] = Array(text.indices) + [text.endIndex]
        check(ix.count == w + 1, "grapheme fixture")
        func intervals(_ mask: Int) -> [Range<String.Index>] {
            represent(mask, width: w).map { ix[$0.lowerBound]..<ix[$0.upperBound] }
        }
        for mask in 0..<n {
            var a = OmniKitRangeSetTypes.RangeSet((0..<w).reversed().filter { mask & 1 << $0 != 0 }.map { ix[$0]..<ix[$0+1] })
            let originalRanges = a.ranges
            let snapshot = TextSelection(ranges: a)
            let canonical = TextSelection(ranges: OmniKitRangeSetTypes.RangeSet(intervals(mask)))
            check(snapshot == canonical && snapshot.hashValue == canonical.hashValue, "string multi equality \(mask)")
            check(Set([snapshot, canonical]).count == 1, "string multi hash consistency")
            if case .multiSelection(let selected) = snapshot.indices {
                check(Array(selected.ranges) == intervals(mask), "normalized boundaries")
                let selectedStrings = Array(selected.ranges).map { String(text[$0]) }
                let expectedStrings = represent(mask, width: w).map { String(text[ix[$0.lowerBound]..<ix[$0.upperBound]]) }
                check(selectedStrings == expectedStrings, "grapheme substrings")
            } else { fatalError("multiSelection lost") }
            for other in 0..<n {
                let b = OmniKitRangeSetTypes.RangeSet(intervals(other))
                var union = a
                union.formUnion(b)
                check(Array(union.ranges) == intervals(mask | other), "string union")
                check(Array(a.subtracting(b).ranges) == intervals(mask & ~other), "string subtract")
                check(a.isSubset(of: b) == (mask & other == mask), "string subset")
            }
            a.insert(contentsOf: ix[0]..<ix[w])
            if mask != all { check(TextSelection(ranges: a) != snapshot, "string copy differs") }
            check(snapshot == canonical && Array(originalRanges) == intervals(mask), "string copies stable")
        }

        print("RANGESET_PROPERTY_PASS assertions=\(checks) integerMasks=\(n) integerPairs=\(n*n) intervalMutations=\(n*possible.count*2) intervalTriples=\(possible.count*possible.count*possible.count) stringPairs=\(n*n)")

        // Swift's documented formUnion complexity is O(m+n). Count bound
        // comparisons, not elapsed time, using disjoint interleaving input.
        // https://docs.swift.org/latest/documentation/swift/rangeset/formunion(_:)/
        var comparisonFailures: [String] = []
        for size in [128, 256, 512, 1024, 2048] {
            var a = OmniKitRangeSetTypes.RangeSet((0..<size).map { countRange(4*$0) })
            let b = OmniKitRangeSetTypes.RangeSet((0..<size).map { countRange(4*$0+2) })
            Counted.comparisons = 0
            a.formUnion(b)
            let count = Counted.comparisons
            check(a.ranges.count == 2*size, "disjoint union output")
            check(a.ranges.map { $0.lowerBound.value } == (0..<2*size).map { $0*2 }, "disjoint union positions")
            let limit = 16 * (size + size)
            print("RANGESET_UNION_COMPARISONS n=\(size)+\(size) count=\(count) limit=\(limit)")
            if count > limit { comparisonFailures.append("\(size)+\(size): \(count) > \(limit)") }

            // The input lists themselves are disjoint, but one bridges
            // all gaps in the other. The result is a single range.
            var touching = OmniKitRangeSetTypes.RangeSet((0..<size).map { countRange(2*$0) })
            let bridge = OmniKitRangeSetTypes.RangeSet((0..<size).map { countRange(2*$0+1) })
            Counted.comparisons = 0
            touching.formUnion(bridge)
            let touchingCount = Counted.comparisons
            check(touching.ranges.count == 1, "touching union count")
            check(touching.ranges[0].lowerBound.value == 0 && touching.ranges[0].upperBound.value == 2*size, "touching union bounds")
            if touchingCount > limit { comparisonFailures.append("touching \(size)+\(size): \(touchingCount) > \(limit)") }
        }
        check(comparisonFailures.isEmpty, "formUnion linear comparison budget: \(comparisonFailures)")
        print("RANGESET_FORMUNION_LINEAR_PASS sizes=128...2048 limit=16*(m+n) disjoint=interleaved touching=coalesced")

        // Subtraction works on normalized lists. Measure its traversal only,
        // not input construction or the independent result comparisons.
        func difference(_ label: String, _ left: [Range<Int>], _ right: [Range<Int>],
                        _ expected: [Range<Int>], comparisonLimit: Int? = nil) {
            func make(_ values: [Range<Int>]) -> OmniKitRangeSetTypes.RangeSet<Counted> {
                OmniKitRangeSetTypes.RangeSet(values.map {
                    Counted(value: $0.lowerBound)..<Counted(value: $0.upperBound)
                })
            }
            let a = make(left), b = make(right)
            Counted.comparisons = 0
            let result = a.subtracting(b)
            let count = Counted.comparisons
            check(result.ranges.map { $0.lowerBound.value..<$0.upperBound.value } == expected, label)
            let limit = comparisonLimit ?? 16 * (1 + left.count + right.count)
            print("RANGESET_DIFFERENCE_COMPARISONS \(label) count=\(count) limit=\(limit)")
            if count > limit { comparisonFailures.append("\(label): \(count) > \(limit)") }
        }
        let size = 2048
        let left = (0..<size).map { (4 * $0)..<(4 * $0 + 2) }
        let holes = (0..<size).map { (4 * $0 + 1)..<(4 * $0 + 2) }
        let touching = (0..<size).map { (4 * $0 + 2)..<(4 * $0 + 3) }
        difference("touching", left, touching, left)
        difference("trim", left, holes, (0..<size).map { (4 * $0)..<(4 * $0 + 1) })
        let upper = 4 * size - 2
        let gaps = (1..<size).map { (4 * $0 - 2)..<(4 * $0 + 1) }
        difference("split", [0..<upper], holes, [0..<1] + gaps)
        difference("span", left, [1..<(upper - 1)], [0..<1, (upper - 1)..<upper])
        difference("empty-left", [], holes, [])
        difference("empty-right", left, [], left)
        // A whole-list envelope check can return the unchanged value
        // without walking either list, including exact endpoint contact.
        difference("before", left, [-2 ..< -1], left, comparisonLimit: 8)
        difference("before-touching", left, [-1..<0], left, comparisonLimit: 8)
        difference("after", left, [(upper + 1)..<(upper + 2)], left, comparisonLimit: 8)
        difference("after-touching", left, [upper..<(upper + 1)], left, comparisonLimit: 8)
        check(comparisonFailures.isEmpty, "subtracting linear comparison budget: \(comparisonFailures)")

        // Sparse source intervals against a large cut set should jump over
        // irrelevant preceding cuts instead of repeating a linear prefix
        // scan for every independent request. The dense fixtures above
        // retain their linear budget; these count only new sparse searches.
        let cutCount = 4096
        let sparseCuts = (0..<cutCount).map { (4 * $0 + 1)..<(4 * $0 + 3) }
        let tail = 4 * (cutCount - 1)
        let middleCut = 4 * (cutCount / 2)
        difference("sparse-tail-trim", [tail..<(tail + 4)], sparseCuts,
                   [tail..<(tail + 1), (tail + 3)..<(tail + 4)], comparisonLimit: 64)
        let gap = (middleCut + 3)..<(middleCut + 4)
        difference("sparse-middle-gap", [gap], sparseCuts, [gap], comparisonLimit: 64)
        let tailGap = (tail - 1)..<(tail + 1)
        difference("sparse-tail-contact", [tailGap], sparseCuts, [tailGap], comparisonLimit: 64)
        let starts = [0, 256, 1024, cutCount / 2, cutCount - 1].map { 4 * $0 }
        difference("sparse-jumps", starts.map { $0..<($0 + 4) }, sparseCuts,
                   starts.flatMap { [$0..<($0 + 1), ($0 + 3)..<($0 + 4)] }, comparisonLimit: 300)
        // Brackets near powers of two and an incomplete final bracket
        // exercise clipping the probe to the available cut count.
        for count in [127, 128, 129, 2047, 2048, 2049] {
            let prefix = Array(sparseCuts.prefix(count))
            let x = 4 * (count - 1)
            difference("sparse-bracket-\(count)", [x..<(x + 4)], prefix,
                       [x..<(x + 1), (x + 3)..<(x + 4)], comparisonLimit: 64)
        }
        check(comparisonFailures.isEmpty, "subtracting sparse comparison budget: \(comparisonFailures)")

        // Count only construction, separately from building the input and
        // checking its value. This is a backport performance bound, not a
        // complexity promise made by the public initializer.
        func construction(_ label: String, _ input: [Range<Int>],
                          _ expected: [Range<Int>], limit: Int) {
            let counted = input.map { Counted(value: $0.lowerBound)..<Counted(value: $0.upperBound) }
            Counted.comparisons = 0
            let result = OmniKitRangeSetTypes.RangeSet(counted)
            let count = Counted.comparisons
            check(result.ranges.map { $0.lowerBound.value..<$0.upperBound.value } == expected, label)
            print("RANGESET_INIT_COMPARISONS \(label) count=\(count) limit=\(limit)")
            if count > limit { comparisonFailures.append("\(label): \(count) > \(limit)") }
        }
        let sorted = (0..<size).map { (4 * $0)..<(4 * $0 + 1) }
        // An odd multiplier permutes all positions in this power-of-two fixture.
        let permuted = (0..<size).map { sorted[($0 * 883) % size] }
        let linearBudget = 8 * size
        let sortBudget = 8 * size * 12 // 1 + log2(2048)
        construction("ordered", sorted, sorted, limit: linearBudget)
        construction("reverse", Array(sorted.reversed()), sorted, limit: sortBudget)
        construction("permuted", permuted, sorted, limit: sortBudget)
        let mixed = (0..<size).map { i -> Range<Int> in
            let k = (i * 883) % size
            return k % 4 == 0 ? k..<k : k..<(k + 2)
        }
        construction("overlap-adjacent-empty", mixed, [1..<(size + 1)], limit: sortBudget)
        let emptyInputs = permuted.map { $0.lowerBound..<$0.lowerBound }
        construction("all-empty-permuted", emptyInputs, [], limit: linearBudget)
        construction("empty", [], [], limit: 0)
        construction("single-empty", [3..<3], [], limit: 4)
        construction("single", [3..<8], [3..<8], limit: 4)
        check(comparisonFailures.isEmpty, "initializer comparison budget: \(comparisonFailures)")

        // Single-interval edits must locate both affected endpoints without
        // walking the whole normalized list. Count bound comparisons only:
        // inserting in the middle may still shift contiguous storage.
        func edit(_ label: String, _ input: [Range<Int>], _ target: Range<Int>,
                  insert: Bool, expected: [Range<Int>]) {
            var set = OmniKitRangeSetTypes.RangeSet(input.map {
                Counted(value: $0.lowerBound)..<Counted(value: $0.upperBound)
            })
            let range = Counted(value: target.lowerBound)..<Counted(value: target.upperBound)
            Counted.comparisons = 0
            if insert { set.insert(contentsOf: range) } else { set.remove(contentsOf: range) }
            let count = Counted.comparisons
            check(set.ranges.map { $0.lowerBound.value..<$0.upperBound.value } == expected, label)
            print("RANGESET_EDIT_COMPARISONS \(label) count=\(count) limit=64")
            if count > 64 { comparisonFailures.append("\(label): \(count) > 64") }
        }
        let middle = size / 2
        let bridge = sorted[middle].upperBound..<sorted[middle + 1].lowerBound
        let coalesced = sorted[middle].lowerBound..<sorted[middle + 1].upperBound
        edit("insert-adjacent-bridge", sorted, bridge, insert: true,
             expected: Array(sorted[..<middle]) + [coalesced] + Array(sorted[(middle + 2)...]))
        edit("remove-touching-gap", sorted, bridge, insert: false, expected: sorted)
        let cut = sorted[2].lowerBound..<sorted[size - 3].upperBound
        edit("remove-many", sorted, cut, insert: false,
             expected: Array(sorted.prefix(2)) + Array(sorted.suffix(2)))

        // Repeated tail appends need no middle-array shifts. A prefix scan
        // on every append would make this sequence quadratic in comparisons.
        let appendInput = (0..<size).map { countRange(4 * $0) }
        var appended = OmniKitRangeSetTypes.RangeSet<Counted>()
        Counted.comparisons = 0
        for range in appendInput { appended.insert(contentsOf: range) }
        let appendCount = Counted.comparisons
        check(appended.ranges.map { $0.lowerBound.value..<$0.upperBound.value } == sorted,
              "sequential append bounds")
        print("RANGESET_EDIT_COMPARISONS append-ordered count=\(appendCount) limit=\(8 * size)")
        if appendCount > 8 * size { comparisonFailures.append("append-ordered: \(appendCount) > \(8 * size)") }
        check(comparisonFailures.isEmpty, "single-interval edit comparison budget: \(comparisonFailures)")

        // Bound comparisons only, excluding fixture construction. A tiny
        // subset near the far end of a much larger normalized set should
        // not scan every earlier range. Close neighbors must still behave
        // as a linear merge, not a separate binary search for every range.
        func subset(_ label: String, _ a: [Range<Int>], _ b: [Range<Int>],
                    expected: Bool, limit: Int) {
            func make(_ values: [Range<Int>]) -> OmniKitRangeSetTypes.RangeSet<Counted> {
                OmniKitRangeSetTypes.RangeSet(values.map {
                    Counted(value: $0.lowerBound)..<Counted(value: $0.upperBound)
                })
            }
            let smaller = make(a), larger = make(b)
            Counted.comparisons = 0
            let result = smaller.isSubset(of: larger)
            let count = Counted.comparisons
            check(result == expected, label)
            print("RANGESET_SUBSET_COMPARISONS \(label) count=\(count) limit=\(limit)")
            if count > limit { comparisonFailures.append("\(label): \(count) > \(limit)") }
        }
        subset("tail-single", [left[size - 1]], left, expected: true, limit: 32)
        subset("middle-contained", [holes[size / 2]], left, expected: true, limit: 32)
        subset("after-tail", [upper..<(upper + 1)], left, expected: false, limit: 32)
        subset("tail-gap", [touching[size - 2]], left, expected: false, limit: 32)
        subset("spans-gap", [(left[size - 2].lowerBound + 1)..<upper], left, expected: false, limit: 32)
        subset("sparse-jumps", [left[0], left[31], left[255], left[size / 2], left[size - 1]],
               left, expected: true, limit: 128)
        // Succeeding ranges can fit the same range in the other set; its
        // index is reusable. Equal-size and interleaved dense inputs use
        // the previous implementation's actual comparison limits.
        subset("same-container", sorted, [0..<upper], expected: true, limit: 3 * size)
        subset("dense-equal", left, left, expected: true, limit: 4 * size - 1)
        subset("dense-contained", holes, left, expected: true, limit: 4 * size - 1)
        subset("dense-alternate", stride(from: 0, to: size, by: 2).map { left[$0] }, left,
               expected: true, limit: 5 * size / 2 - 2)
        subset("empty", [], left, expected: true, limit: 0)
        subset("empty-other", [left[0]], [], expected: false, limit: 0)
        check(comparisonFailures.isEmpty, "isSubset comparison budget: \(comparisonFailures)")

        // Exercise the exponential bracket and its final capped step on
        // power-of-two and nearby non-power-of-two array sizes. A lookup
        // for every exact range must succeed, and every intervening gap
        // (including the gap past the final endpoint) must fail.
        var subsetLookups = 0
        var maxSubsetComparisons = 0
        for count in [1, 2, 3, 127, 128, 129, 255, 256, 257, 1023, 1024, 1025, 2047, 2048] {
            let containers = OmniKitRangeSetTypes.RangeSet(left.prefix(count).map {
                Counted(value: $0.lowerBound)..<Counted(value: $0.upperBound)
            })
            for i in 0..<count {
                for (range, expected) in [(left[i], true), (touching[i], false)] {
                    let candidate = OmniKitRangeSetTypes.RangeSet(
                        Counted(value: range.lowerBound)..<Counted(value: range.upperBound))
                    Counted.comparisons = 0
                    let result = candidate.isSubset(of: containers)
                    maxSubsetComparisons = Swift.max(maxSubsetComparisons, Counted.comparisons)
                    subsetLookups += 1
                    check(result == expected, "subset bracket \(count) \(i) \(expected)")
                }
            }
        }
        check(maxSubsetComparisons <= 32, "subset logarithmic lookup maximum \(maxSubsetComparisons)")
        print("RANGESET_SUBSET_BRACKETS_PASS lookups=\(subsetLookups) maxComparisons=\(maxSubsetComparisons)")
    }
}
