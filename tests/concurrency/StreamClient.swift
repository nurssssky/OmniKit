import Dispatch

private enum TestError: Error {
    case disconnected(Int)
}

private actor Reader {
    private var received = 0

    func read() async {
        let (values, sender) = AsyncStream<Int>.makeStream(bufferingPolicy: .bufferingNewest(1))
        sender.yield(1)
        guard case .dropped(1) = sender.yield(27) else { preconditionFailure("overflow") }
        var reader = values.makeAsyncIterator()
        let first = await reader.next(isolation: self)
        precondition(first == 27)
        DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(50)) {
            sender.yield(15)
            sender.finish()
        }
        let second = await reader.next(isolation: self)
        let end = await reader.next(isolation: self)
        received = (first ?? 0) + (second ?? 0)
        precondition(received == 42 && end == nil)
        guard case .terminated = sender.yield(5) else { preconditionFailure("finish") }
        print("STREAM_PASS dropped=1 sum=\(received) finish=nil")
    }

    func readThrowing() async {
        let (values, sender) = AsyncThrowingStream<String, Error>.makeStream(bufferingPolicy: .bufferingOldest(1))
        sender.yield("held")
        guard case .dropped("ignored") = sender.yield("ignored") else { preconditionFailure("overflow") }
        sender.finish(throwing: TestError.disconnected(7))
        var reader = values.makeAsyncIterator()
        do {
            let first = try await reader.next(isolation: self)
            precondition(first == "held")
            _ = try await reader.next(isolation: self)
            preconditionFailure("missing error")
        } catch TestError.disconnected(let n) {
            precondition(n == 7)
        } catch {
            preconditionFailure("wrong error")
        }
        do {
            let end = try await reader.next(isolation: self)
            precondition(end == nil)
        } catch {
            preconditionFailure("repeated error")
        }
        print("THROWING_STREAM_PASS value=held error=7 finish=nil")
    }
}

#if !OD_EMBEDDED
@main
#endif
struct StreamClient {
    static func main() async {
        let reader = Reader()
        await reader.read()
        await reader.readThrowing()
    }
}
