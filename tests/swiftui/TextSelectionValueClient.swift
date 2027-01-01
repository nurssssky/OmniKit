import OmniKitTextSelectionTypes
import OmniKitRangeSetTypes

@inline(never)
private func genericEqual<T: Equatable>(_ lhs: T, _ rhs: T) -> Bool { lhs == rhs }

@main
struct TextSelectionValueClient {
    static func main() {
        let text = "a👩🏽‍🚀e\u{301}בz"
        let a = text.startIndex
        let emoji = text.index(after: a)
        let accent = text.index(after: emoji)
        let hebrew = text.index(after: accent)
        let z = text.index(after: hebrew)
        let end = text.endIndex

        let caret = TextSelection(insertionPoint: emoji)
        let emptyRange = TextSelection(range: emoji..<emoji)
        precondition(caret == emptyRange && caret.isInsertion)
        precondition(caret.affinity == .automatic)
        if case .selection(let range) = caret.indices {
            precondition(range.lowerBound == emoji && range.upperBound == emoji)
        } else { preconditionFailure("caret must be a zero-length single range") }

        let selected = TextSelection(range: emoji..<hebrew)
        precondition(!selected.isInsertion && selected != caret)
        if case .selection(let range) = selected.indices {
            precondition(text[range] == "👩🏽‍🚀e\u{301}")
        } else { preconditionFailure("single selection representation") }

        let tail = TextSelection(insertionPoint: end)
        precondition(tail.isInsertion && tail != caret)

        let spans = RangeSet([a..<emoji, hebrew..<z])
        let reversed = RangeSet([hebrew..<z, a..<emoji])
        let multi = TextSelection(ranges: spans)
        let sameMulti = TextSelection(ranges: reversed)
        precondition(!multi.isInsertion && multi == sameMulti && multi != selected)
        if case .multiSelection(let ranges) = multi.indices {
            var result: [String] = []
            for range in ranges.ranges { result.append(String(text[range])) }
            precondition(result == ["a", "ב"])
        } else { preconditionFailure("multiple ranges must remain disjoint") }

        precondition(Set([caret, emptyRange, selected, multi, sameMulti, tail]).count == 4)
        precondition(Set([caret.indices, emptyRange.indices, selected.indices, multi.indices, sameMulti.indices]).count == 3)
        precondition(Set([TextSelectionAffinity.automatic, .upstream, .downstream]).count == 3)
        precondition(caret.hashValue == emptyRange.hashValue)
        precondition(caret.indices == emptyRange.indices)
        precondition(caret.indices.hashValue == emptyRange.indices.hashValue)
        precondition(caret.affinity.hashValue == TextSelectionAffinity.automatic.hashValue)
        var oneHasher = Hasher(), twoHasher = Hasher()
        caret.hash(into: &oneHasher)
        emptyRange.hash(into: &twoHasher)
        precondition(oneHasher.finalize() == twoHasher.finalize())
        var oneIndices = Hasher(), twoIndices = Hasher()
        caret.indices.hash(into: &oneIndices)
        emptyRange.indices.hash(into: &twoIndices)
        precondition(oneIndices.finalize() == twoIndices.finalize())
        var oneAffinity = Hasher(), twoAffinity = Hasher()
        caret.affinity.hash(into: &oneAffinity)
        TextSelectionAffinity.automatic.hash(into: &twoAffinity)
        precondition(oneAffinity.finalize() == twoAffinity.finalize())
        precondition(caret[keyPath: \.isInsertion] && caret[keyPath: \.indices] == emptyRange.indices)
        precondition(caret[keyPath: \.affinity] == .automatic)
        precondition(genericEqual(caret, emptyRange))
        precondition(genericEqual(caret.indices, emptyRange.indices))
        precondition(genericEqual(caret.affinity, .automatic))
        precondition(caret[keyPath: \.hashValue] == emptyRange.hashValue)
        precondition(caret.indices[keyPath: \.hashValue] == emptyRange.indices.hashValue)
        precondition(caret.affinity[keyPath: \.hashValue] == TextSelectionAffinity.automatic.hashValue)

        var input = spans
        let saved = TextSelection(ranges: input)
        // The currently gated Core already provides init(range) and
        // formUnion; do not make a client require new exported Core APIs.
        input.formUnion(RangeSet(emoji..<hebrew))
        precondition(TextSelection(ranges: input) != saved)
        precondition(saved == multi)

        let noRanges = TextSelection(ranges: RangeSet<String.Index>())
        precondition(!noRanges.isInsertion && noRanges != caret)
        print("TEXT_SELECTION_VALUE_CLIENT_PASS insertion=empty single=unicode multi=disjoint hash=consistent copy=preserved")
    }
}
