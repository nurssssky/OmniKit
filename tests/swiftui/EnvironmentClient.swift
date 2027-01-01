import Observation
import SwiftUI
import UIKit

private final class HeightModel: Observable {
    let height: CGFloat
    init(_ height: CGFloat) { self.height = height }
}

private struct EnvironmentFixture: View {
    @Environment(SwiftUIClient.SampleObservable.self) var required
    @Environment(SwiftUIClient.SampleObservable.self) var optional: SwiftUIClient.SampleObservable?
    @Environment(HeightModel.self) var height: HeightModel?
    @Environment(\.labelsVisibility) var labels
    @Environment(\.navigationLinkIndicatorVisibility) var indicators
    @Environment(\.backgroundProminence) var prominence

    var body: some View {
        let w = optional === required ? CGFloat(required.count) : 1
        let h = height?.height ?? 5
        return Color.red.frame(width: labels == .hidden && indicators == .hidden ? w : 2, height: prominence == .increased ? h : 3)
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyEnvironment() {
        let model = SampleObservable()
        model.count = 37
        let height = HeightModel(19)
        var a = EnvironmentValues()
        precondition(a[SampleObservable.self] == nil && a.backgroundProminence == .standard)
        a[SampleObservable.self] = model
        a[HeightModel.self] = height
        a.appearsActive = true
        a.isSceneCaptured = true
        a.labelsVisibility = .visible
        var b = a
        b[SampleObservable.self] = nil
        b.appearsActive = false
        b.isSceneCaptured = false
        b.labelsVisibility = .hidden
        b.backgroundProminence = .increased
        precondition(a[SampleObservable.self] === model && b[SampleObservable.self] == nil)
        precondition(b[HeightModel.self] === height)
        precondition(a.appearsActive && !b.appearsActive && a.isSceneCaptured && !b.isSceneCaptured)
        precondition(a.labelsVisibility == .visible && b.labelsVisibility == .hidden)
        precondition(a.backgroundProminence == .standard && b.backgroundProminence == .increased)
        precondition(a.accessibilityPlayAnimatedImages == !a.accessibilityReduceMotion)
        let root = EnvironmentFixture()
            .environment(model)
            .labelsVisibility(.hidden)
            .navigationLinkIndicatorVisibility(.hidden)
            .toolbarVisibility(.visible, for: .navigationBar, .bottomBar)
            .environment(\.backgroundProminence, .increased)
        let empty = ImageRenderer(content: root).uiImage
        precondition(empty?.size == CGSize(width: 37, height: 5))
        let filled = ImageRenderer(content: root.environment(height)).uiImage
        precondition(filled?.size == CGSize(width: 37, height: 19))
        let shadowed = root.environment(HeightModel?.none).environment(height)
        precondition(ImageRenderer(content: shadowed).uiImage?.size == empty?.size)
        let hidden = root
            .environment(\.appearsActive, false)
            .environment(\.isSceneCaptured, true)
            .listSectionSpacing(.custom(9))
            .listSectionSpacing(6)
        precondition(ImageRenderer(content: hidden).uiImage?.size == empty?.size)
        print("SWIFTUI_ENVIRONMENT_PASS typed=37x19 optional=37x5 shadow=nil copied=independent")
    }
}
