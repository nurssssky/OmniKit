import Foundation

// Date advances while the tablet sleeps. Use the same monotonic clock as
// playback and wait for a rendered result, with a bound on active time.
extension SwiftUIClient {
    @MainActor
    static func runFrames(for interval: TimeInterval = 1, until ready: () -> Bool = { false }) {
        let deadline = ProcessInfo.processInfo.systemUptime + interval
        while !ready() && ProcessInfo.processInfo.systemUptime < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }
}
