import Foundation

// Actual Swift 5.8 task groups. The build fixture compiles the drain/catch
// block from DiscardingTaskGroup.swift, substituting only the public legacy
// group and the pre-isolation spellings. No raw runtime group is constructed.
private enum GroupFailure: Error, Equatable { case child, body }

private actor SiblingState {
    private var started = false
    private(set) var cancellation: Bool?

    func start() { started = true }
    func waitForStart() async {
        while !started { await Task.yield() }
    }
    func finish(cancelled: Bool) { cancellation = cancelled }
}

@main
struct DiscardingLifecycleHostTest {
    static func main() async {
        let success = await runSuccess()
        let child = await runFailure(failBody: false)
        let body = await runFailure(failBody: true)
        guard success && child && body else {
            print("DISCARDING_LIFECYCLE_FAIL success=\(success) child=\(child) body=\(body)")
            exit(1)
        }
        print("DISCARDING_LIFECYCLE_PASS success=true child=cancelled_and_drained body=preserved_and_drained")
    }

    private static func runSuccess() async -> Bool {
        let state = SiblingState()
        do {
            let result = try await hostDiscardingLifecycle { group in
                group.addTask { await state.finish(cancelled: Task.isCancelled) }
                return 42
            }
            let observed = await state.cancellation
            return result == 42 && observed == false
        } catch { return false }
    }

    private static func runFailure(failBody: Bool) async -> Bool {
        let state = SiblingState()
        do {
            _ = try await hostDiscardingLifecycle { group -> Int in
                group.addTask {
                    await state.start()
                    do {
                        // Bounded wait so the old drain-all-before-cancel
                        // behavior fails without hanging the host suite.
                        try await Task.sleep(nanoseconds: 1_000_000_000)
                    } catch {}
                    await state.finish(cancelled: Task.isCancelled)
                }
                if failBody {
                    await state.waitForStart()
                    throw GroupFailure.body
                }
                group.addTask {
                    await state.waitForStart()
                    throw GroupFailure.child
                }
                return 42
            }
            return false
        } catch {
            let expected: GroupFailure = failBody ? .body : .child
            let observed = await state.cancellation
            return (error as? GroupFailure) == expected && observed == true
        }
    }
}
