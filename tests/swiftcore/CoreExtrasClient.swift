import Foundation

private final class Box: CustomStringConvertible {
    let id: Int
    init(_ id: Int) { self.id = id }
    var description: String { "\(id)" }
}

private struct Envelope<T: Codable>: Codable {
    let value: T?
}

@main
struct CoreExtrasClient {
    static func main() throws {
        // 1. String._validate (UTF-8 valid/invalid, UTF-16 valid/invalid surrogate)
        let validUTF8 = Array("Cafe\u{301}!".utf8)
        let invalidUTF8: [UInt8] = [0x61, 0xFF, 0x62]
        precondition(validUTF8.withUnsafeBufferPointer { String(validating: $0, as: UTF8.self) } == "Cafe\u{301}!")
        precondition(invalidUTF8.withUnsafeBufferPointer { String(validating: $0, as: UTF8.self) } == nil)
        let validUTF16 = Array("hi😀".utf16)
        let loneSurrogate: [UInt16] = [0xD83D]
        precondition(validUTF16.withUnsafeBufferPointer { String(validating: $0, as: UTF16.self) } == "hi😀")
        precondition(loneSurrogate.withUnsafeBufferPointer { String(validating: $0, as: UTF16.self) } == nil)
        print("STRING_VALIDATE_PASS utf8=ok invalid=nil utf16=ok surrogate=nil")

        // 2. Never: Encodable / Decodable (via JSONEncoder / JSONDecoder)
        let empty = Envelope<Never>(value: nil)
        let encoded = try JSONEncoder().encode(empty)
        let decoded = try JSONDecoder().decode(Envelope<Never>.self, from: encoded)
        precondition(decoded.value == nil)
        var failed = false
        do {
            _ = try JSONDecoder().decode(Never.self, from: Data("null".utf8))
        } catch {
            failed = true
        }
        precondition(failed)
        print("NEVER_CODABLE_PASS nil_roundtrip=ok direct_decode_throws=true")

        // 3. Array / ContiguousArray AnyObject specializations
        var objects: [AnyObject] = []
        var copy = objects
        for i in 0..<20 {
            objects.append(Box(i))
            if i == 5 { copy = objects }
        }
        precondition(objects.count == 20 && copy.count == 6)
        var contiguous = ContiguousArray<AnyObject>()
        contiguous.reserveCapacity(12)
        for i in 0..<20 { contiguous.append(Box(i)) }
        precondition(contiguous.count == 20 && (contiguous[19] as? Box)?.id == 19)
        print("ARRAY_ANYOBJECT_PASS array=20 cow=6 contiguous=20")

        // 4. RangeSet (all 13 Claude libswiftCore symbols)
        var set = RangeSet<Int>()
        precondition(set.isEmpty)
        let single = RangeSet(5..<10)
        precondition(!single.isEmpty)
        let merged = RangeSet([1..<4, 3..<6, 10..<12, 12..<15])
        precondition(Array(merged.ranges) == [1..<6, 10..<15])
        set.formUnion(merged)
        set.formUnion(single)
        precondition(Array(set.ranges) == [1..<10, 10..<15] || Array(set.ranges) == [1..<15])
        precondition(Array(set.ranges) == [1..<15])
        precondition(single.isSubset(of: set))
        precondition(!set.isSubset(of: single))
        let removed = set.subtracting(RangeSet(4..<12))
        precondition(Array(removed.ranges) == [1..<4, 12..<15])
        print("RANGESET_PASS merged=1..<15 subset=true sub=1..<4,12..<15")
    }
}
