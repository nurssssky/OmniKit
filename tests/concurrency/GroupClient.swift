import Dispatch

private enum GroupFailure: Error {
    case unavailable(Int)
}

#if !OD_EMBEDDED
@main
#endif
struct GroupClient {
    @MainActor
    static func main() async {
        MainActor.assertIsolated()
        let sum = await withTaskGroup(of: Int.self, returning: Int.self, isolation: MainActor.shared) { group in
            dispatchPrecondition(condition: .onQueue(.main))
            group.addTask { 19 }
            let first = await group.next(isolation: MainActor.shared)
            group.addTask { 23 }
            var iterator = group.makeAsyncIterator()
            let second = await iterator.next(isolation: MainActor.shared)
            let end = await iterator.next(isolation: MainActor.shared)
            precondition(end == nil)
            group.addTask { 5 }
            await group.waitForAll(isolation: MainActor.shared)
            precondition(group.isEmpty)
            dispatchPrecondition(condition: .onQueue(.main))
            return (first ?? 0) + (second ?? 0)
        }
        precondition(sum == 42)
        do {
            try await withThrowingTaskGroup(of: String.self, isolation: MainActor.shared) { group in
                dispatchPrecondition(condition: .onQueue(.main))
                group.addTask { "value" }
                let value = try await group.next(isolation: MainActor.shared)
                precondition(value == "value")
                group.addTask { throw GroupFailure.unavailable(9) }
                var iterator = group.makeAsyncIterator()
                _ = try await iterator.next(isolation: MainActor.shared)
            }
            preconditionFailure("missing child error")
        } catch GroupFailure.unavailable(let value) {
            precondition(value == 9)
        } catch {
            preconditionFailure("wrong child error")
        }
        print("GROUP_PASS sum=42 drained=true childError=9")
        await testThrowingContinuation()
        await testCancellation()
    }

    @MainActor
    private static func testThrowingContinuation() async {
        do {
            let value: Int = try await withCheckedThrowingContinuation(isolation: MainActor.shared) { continuation in
                dispatchPrecondition(condition: .onQueue(.main))
                DispatchQueue.global().async { continuation.resume(returning: 17) }
            }
            precondition(value == 17)
            let _: Int = try await withCheckedThrowingContinuation(isolation: MainActor.shared) { continuation in
                continuation.resume(throwing: GroupFailure.unavailable(2))
            }
            preconditionFailure("missing continuation error")
        } catch GroupFailure.unavailable(let value) {
            precondition(value == 2)
        } catch {
            preconditionFailure("wrong continuation error")
        }
        print("THROWING_CONTINUATION_PASS value=17 error=2")
    }

    @MainActor
    private static func testCancellation() async {
        for alreadyCancelled in [false, true] {
            let (events, signal) = AsyncStream<Int>.makeStream()
            let task = Task { @MainActor in
                if alreadyCancelled { withUnsafeCurrentTask { $0?.cancel() } }
                return await withTaskCancellationHandler(operation: {
                    dispatchPrecondition(condition: .onQueue(.main))
                    if !alreadyCancelled { withUnsafeCurrentTask { $0?.cancel() } }
                    return Task.isCancelled
                }, onCancel: {
                    signal.yield(1)
                }, isolation: MainActor.shared)
            }
            let cancelled = await task.value
            signal.finish()
            var iterator = events.makeAsyncIterator()
            let count = await iterator.next(isolation: MainActor.shared)
            let end = await iterator.next(isolation: MainActor.shared)
            precondition(cancelled && count == 1 && end == nil)
        }
        print("CANCELLATION_PASS pending=1 active=1")
        await testStartOnMainActor()
    }

    @MainActor
    private static func testStartOnMainActor() async {
        let plain = Task<Int, Never>.startOnMainActor { @MainActor in
            dispatchPrecondition(condition: .onQueue(.main))
            return 21
        }
        let plainValue = await plain.value
        precondition(plainValue == 21)
        let throwing = Task<Int, any Error>.startOnMainActor { @MainActor in
            dispatchPrecondition(condition: .onQueue(.main))
            return 42
        }
        let value = try? await throwing.value
        precondition(value == 42)
        print("START_ON_MAIN_ACTOR_PASS plain=21 throwing=42")
        await testDiscardingTaskGroups()
    }

    @MainActor
    private static func testDiscardingTaskGroups() async {
        let result = await withDiscardingTaskGroup(returning: Int.self, isolation: MainActor.shared) { group in
            dispatchPrecondition(condition: .onQueue(.main))
            group.cancelAll()
            precondition(group.isCancelled)
            return 77
        }
        precondition(result == 77)
        do {
            _ = try await withThrowingDiscardingTaskGroup(returning: Int.self, isolation: MainActor.shared) { group in
                dispatchPrecondition(condition: .onQueue(.main))
                group.cancelAll()
                precondition(group.isCancelled)
                throw GroupFailure.unavailable(5)
            }
            preconditionFailure("missing discarding error")
        } catch GroupFailure.unavailable(let code) {
            precondition(code == 5)
        } catch {
            preconditionFailure("wrong discarding error")
        }
        print("DISCARDING_GROUP_PASS result=77 cancelled=true error=5")
        await testTaskExecutorPreference()
    }

    @MainActor
    private static func testTaskExecutorPreference() async {
        let value = await withTaskExecutorPreference(nil, isolation: MainActor.shared) {
            dispatchPrecondition(condition: .onQueue(.main))
            return 99
        }
        precondition(value == 99)
        do {
            _ = try await withTaskExecutorPreference(nil, isolation: MainActor.shared) { () throws -> Int in
                throw GroupFailure.unavailable(3)
            }
            preconditionFailure("missing executor preference error")
        } catch GroupFailure.unavailable(let code) {
            precondition(code == 3)
        } catch {
            preconditionFailure("wrong executor preference error")
        }
        let fakeJobPtr = UnsafeMutableRawPointer(bitPattern: 0x1234)!
        let ujobIn = unsafeBitCast(fakeJobPtr, to: UnownedJob.self)
        let ejob = ExecutorJob(ujobIn)
        let ujobOut = UnownedJob(ejob)
        precondition(unsafeBitCast(ujobOut, to: UInt.self) == 0x1234)
        print("TASK_EXECUTOR_PASS pref=99 error=3 jobRoundTrip=ok")
    }
}

private extension Task where Failure == Never {
    @_silgen_name("$sScTss5NeverORs_rlE16startOnMainActor8priority_ScTyxABGScPSg_xyYaYbScMYccntFZ")
    static func startOnMainActor(
        priority: TaskPriority? = nil,
        @_implicitSelfCapture operation: @escaping @MainActor () async -> Success
    ) -> Task<Success, Never>
}

private extension Task where Failure == any Error {
    @_silgen_name("$sScTss5Error_pRs_rlE16startOnMainActor8priority_ScTyxsAA_pGScPSg_xyYaYbKScMYccntFZ")
    static func startOnMainActor(
        priority: TaskPriority? = nil,
        @_implicitSelfCapture operation: @escaping @MainActor () async throws -> Success
    ) -> Task<Success, any Error>
}
