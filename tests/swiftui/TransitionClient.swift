import SwiftUI
import UIKit

private struct InsetOnEntry: Transition {
    static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.padding(phase == .willAppear ? 4 : (phase.isIdentity ? 0 : 2))
    }
}

private struct DefaultTransition: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.opacity(phase.isIdentity ? 1 : 0)
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyTransitions() {
        let view = Color.red.frame(width: 11, height: 7)
        precondition(String(reflecting: TransitionPhase.self).hasSuffix(".TransitionPhase"))
        let before = ImageRenderer(content: view).uiImage!
        let identity = ImageRenderer(content: InsetOnEntry().apply(content: view, phase: .identity)).uiImage!
        let entry = ImageRenderer(content: InsetOnEntry().apply(content: view, phase: .willAppear)).uiImage!
        let exit = ImageRenderer(content: InsetOnEntry().apply(content: view, phase: .didDisappear)).uiImage!
        precondition(identity.pngData() == before.pngData())
        precondition(entry.size == CGSize(width: 19, height: 15))
        precondition(exit.size == CGSize(width: 15, height: 11))
        precondition(TransitionPhase.willAppear.value == -1 && TransitionPhase.didDisappear.value == 1)
        precondition(!InsetOnEntry.properties.hasMotion && DefaultTransition.properties.hasMotion)
        let push = PushTransition(edge: .bottom)
        let scale = ScaleTransition(0.5, anchor: .top)
        precondition(push.edge == .bottom && scale.scale == 0.5 && scale.anchor == .top)
        let combined = push.combined(with: scale)
        let middle = ImageRenderer(content: combined.apply(content: view, phase: .identity)).uiImage
        precondition(middle?.pngData() == before.pngData())
        let hidden = ImageRenderer(content: combined.apply(content: view, phase: .willAppear)).uiImage
        precondition(hidden != nil && hidden?.pngData() != before.pngData())
        let custom = view.transition(AnyTransition(InsetOnEntry()))
        precondition(ImageRenderer(content: custom).uiImage?.size == before.size)
        let scoped = view
            .animation(nil) { $0.padding(2) }
            .transaction({ $0.disablesAnimations = true }) { $0.padding(3) }
        precondition(ImageRenderer(content: scoped).uiImage?.size == CGSize(width: 21, height: 17))
        print("SWIFTUI_TRANSITION_PASS custom=19x15,11x7,15x11 identity=pixels push=ok scale=ok scoped=21x17")
    }
}
