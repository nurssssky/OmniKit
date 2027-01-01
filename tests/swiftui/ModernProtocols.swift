import SwiftUI
import UIKit

@MainActor
private final class RecordedUpdates {
    let label = UILabel()
    let controller = UIViewController()
    var viewChanges = 0
    var viewCompletions = 0
    var controllerChanges = 0
    var controllerCompletions = 0
    var animated = false
}

private struct LabelHost: UIViewRepresentable {
    let events: RecordedUpdates
    let number: Int

    func makeUIView(context: Context) -> UILabel { events.label }

    func updateUIView(_ label: UILabel, context: Context) {
        context.animate {
            label.text = "Value \(number)"
            if number == 2 {
                events.animated = context.transaction.animation != nil && abs(UIView.inheritedAnimationDuration - 0.1) < 0.001
                label.alpha = 0.5
            }
            events.viewChanges += 1
        } completion: {
            events.viewCompletions += 1
        }
    }
}

private struct ControllerHost: UIViewControllerRepresentable {
    let events: RecordedUpdates
    let number: Int

    func makeUIViewController(context: Context) -> UIViewController { events.controller }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        context.animate {
            controller.view.tag = number
            events.controllerChanges += 1
        } completion: {
            events.controllerCompletions += 1
        }
    }
}

private struct RectangleShape: Shape {
    func path(in rect: CGRect) -> Path { Path(rect) }
}

private struct FirstChildLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(.unspecified) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
    }
}

@main
@MainActor
struct ModernProtocols {
    static func main() {
        let events = RecordedUpdates()
        func content(_ number: Int) -> some View {
            VStack {
                LabelHost(events: events, number: number).frame(width: 120, height: 32)
                ControllerHost(events: events, number: number).frame(width: 120, height: 32)
            }
            .transaction { transaction in
                transaction.animation = number == 2 ? .linear(duration: 0.1) : nil
            }
        }
        let host = UIHostingController(rootView: content(1))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 240, height: 160))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.10))
        }
        flush()
        precondition(events.label.text == "Value 1" && events.controller.view.tag == 1)
        host.rootView = content(2)
        flush()
        RunLoop.main.run(until: Date().addingTimeInterval(0.45))
        precondition(events.label.text == "Value 2" && events.controller.view.tag == 2)
        precondition(events.animated && events.label.alpha == 0.5)
        precondition(events.viewChanges >= 2 && events.viewChanges == events.viewCompletions)
        precondition(events.controllerChanges >= 2 && events.controllerChanges == events.controllerCompletions)
        host.view.removeFromSuperview()
        print("SWIFTUI_REPRESENTABLE_PASS view=1,2 controller=1,2 animated=0.5 completions=balanced")

        let actual = FirstChildLayout {
            RectangleShape().fill(Color.blue).frame(width: 23, height: 17)
        }
        let reference = Color.blue.frame(width: 23, height: 17)
        let pixels = ImageRenderer(content: actual).uiImage!
        precondition(pixels.size == CGSize(width: 23, height: 17))
        precondition(pixels.pngData() == ImageRenderer(content: reference).uiImage?.pngData())
        print("SWIFTUI_PROTOCOLS_PASS weakRequirements=4 layout=23x17 shape=pixels")
    }
}
