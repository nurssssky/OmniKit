import SwiftUI
import UIKit

extension SwiftUIClient {
    @MainActor
    static func verifyFeedbackAndGeometry() {
        precondition(SensoryFeedback.impact == .impact(weight: .medium))
        precondition(SensoryFeedback.impact(weight: .light) != .impact(weight: .heavy))
        precondition(SensoryFeedback.impact(flexibility: .soft) != .impact(flexibility: .solid))
        precondition(SensoryFeedback.impact(flexibility: .rigid, intensity: 0.4) != .impact(flexibility: .rigid))
        precondition(SensoryFeedback.Weight.light != .medium && SensoryFeedback.Flexibility.rigid != .solid)
        let patterns: [SensoryFeedback] = [
            .increase, .decrease, .start, .stop, .levelChange, .pathComplete, .alignment
        ]
        for (index, value) in patterns.enumerated() {
            precondition(!patterns.prefix(index).contains(value))
        }

        var conditions: [Int] = []
        var changes: [Int] = []
        var widths: [CGFloat] = []
        func fixture(_ trigger: Int, _ width: CGFloat) -> some View {
            Color.orange.frame(width: width, height: 24)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { old, new in
                    widths += [old, new]
                }
                .sensoryFeedback(.selection, trigger: trigger)
                .sensoryFeedback(.warning, trigger: trigger) { old, new in
                    conditions += [old, new]
                    return old > new
                }
                .sensoryFeedback(trigger: trigger) { old, new in
                    changes += [old, new]
                    return new > old ? .impact(weight: .light, intensity: 0.25) : nil
                }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 160))
        let host = UIHostingController(rootView: fixture(1, 50))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        }
        flush()
        precondition(changes.isEmpty && conditions.isEmpty && widths == [50, 50])
        host.rootView = fixture(2, 50)
        flush()
        host.rootView = fixture(2, 80)
        flush()
        host.rootView = fixture(1, 80)
        flush()
        precondition(conditions == [1, 2, 2, 1] && changes == conditions)
        precondition(widths == [50, 50, 50, 80])
        host.view.removeFromSuperview()
        print("SWIFTUI_FEEDBACK_PASS triggers=1,2,1 conditions=2 width=50,80")
    }
}
