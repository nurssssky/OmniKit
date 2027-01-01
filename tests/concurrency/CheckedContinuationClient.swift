import Dispatch

private actor Counter {
    private var count = 0

    func next() async -> Int {
        await withCheckedContinuation(isolation: self) { continuation in
            count += 1
            let value = count
            DispatchQueue.global().async {
                continuation.resume(returning: value)
            }
        }
    }
}

@main
struct CheckedContinuationClient {
    static func main() async {
        let immediate: Int = await withCheckedContinuation(isolation: nil) { continuation in
            continuation.resume(returning: 42)
        }
        let counter = Counter()
        let first = await counter.next()
        let second = await counter.next()
        precondition(immediate == 42 && first == 1 && second == 2)
        print("CHECKED_CONTINUATION_PASS immediate=\(immediate) actor=\(first),\(second)")
    }
}
