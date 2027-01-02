import Combine
import Foundation
import UIKit
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public protocol TextRenderer: Animatable {
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext)
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize
    var displayPadding: EdgeInsets { get }
}

public extension TextRenderer {
    // Match the source defaults without requiring new provider exports.
    // These bodies can be emitted into SDK-style conforming clients.
    @_alwaysEmitIntoClient
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        text.sizeThatFits(proposal)
    }

    @_alwaysEmitIntoClient
    var displayPadding: EdgeInsets {
        EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)
    }
}

public struct TextProxy {
    fileprivate final class Measurement {
        var subview: LayoutSubview?
        let fallback: CGSize
        init(_ subview: LayoutSubview, fallback: CGSize) {
            self.subview = subview
            self.fallback = fallback
        }
    }

    fileprivate let measurement: Measurement

    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        measurement.subview?.sizeThatFits(proposal) ?? measurement.fallback
    }
}

// Keep the native view mounted once for measurement and accessibility.
// A Canvas draws the renderer output only when the child is a resolved
// SwiftUI Text. A container or unsupported layout keeps its native pixels.
private final class RenderedText: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()
    private var measured: TextTypesetter?
    private(set) var layout: Text.Layout?
    private(set) var revision: UInt = 0

    func update(_ text: TextTypesetter?) {
        guard measured != text else { return }
        measured = text
        layout = text?.measure()
        revision &+= 1
        let pending = revision
        // Publish anchor and drawing changes after SwiftUI's layout pass.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.revision == pending else { return }
            self.objectWillChange.send()
        }
    }
}

private struct RendererLayout<Renderer: TextRenderer>: Layout {
    let renderer: Renderer
    let snapshot: RenderedText

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        let dimensions = view.dimensions(in: proposal)
        let native = CGSize(width: dimensions.width, height: dimensions.height)
        guard TextTypesetter(dimensions) != nil else { return native }
        let measurement = TextProxy.Measurement(view, fallback: native)
        defer { measurement.subview = nil }
        let size = renderer.sizeThatFits(proposal: proposal, text: TextProxy(measurement: measurement))
        guard size.width.isFinite, size.height.isFinite, size.width >= 0, size.height >= 0 else { return native }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let view = subviews.first else { snapshot.update(nil); return }
        let proposed = ProposedViewSize(bounds.size)
        snapshot.update(TextTypesetter(view.dimensions(in: proposed)))
        view.place(at: bounds.origin, proposal: proposed)
    }
}

private struct RenderText<Renderer: TextRenderer>: ViewModifier, Animatable {
    var renderer: Renderer
    @StateObject private var snapshot = RenderedText()

    var animatableData: Renderer.AnimatableData {
        get { renderer.animatableData }
        set { renderer.animatableData = newValue }
    }

    func body(content: Content) -> some View {
        let padding = renderer.displayPadding
        let inset = EdgeInsets(top: -padding.top, leading: -padding.leading,
                               bottom: -padding.bottom, trailing: -padding.trailing)
        let render = snapshot
        let revision = render.revision
        return RendererLayout(renderer: renderer, snapshot: render) {
            _UnaryViewAdaptor(content).mask {
                Canvas { context, size in
                    if render.layout == nil {
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 1)))
                    }
                }
            }
        }
        .overlay {
            Canvas { [revision] context, _ in
                guard revision <= render.revision, let layout = render.layout else { return }
                // Negative padding expands the leading/trailing edges in
                // layout direction, while Canvas x is a physical drawing axis.
                let leftPadding = context.environment.layoutDirection == .rightToLeft ? padding.trailing : padding.leading
                context.translateBy(x: leftPadding, y: padding.top)
                renderer.draw(layout: layout, in: &context)
            }
            .padding(inset)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .anchorPreference(key: Text.LayoutKey.self, value: .topLeading) { anchor in
            render.layout.map { [Text.LayoutKey.AnchoredLayout(origin: anchor, layout: $0)] } ?? []
        }
    }
}

// SDK clients construct this single-field frozen modifier inline.
@frozen
public struct _TextRendererViewModifier<Renderer: TextRenderer>: ViewModifier {
    @usableFromInline var renderer: Renderer

    @_alwaysEmitIntoClient
    @usableFromInline
    init(renderer: Renderer) { self.renderer = renderer }

    public typealias Body = Never
    private var bridge: RenderText<Renderer> { RenderText(renderer: renderer) }

    public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        RenderText._makeView(modifier: modifier[\.bridge], inputs: inputs, body: body)
    }

    public static func _makeViewList(
        modifier: _GraphValue<Self>, inputs: _ViewListInputs, body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
    ) -> _ViewListOutputs {
        RenderText._makeViewList(modifier: modifier[\.bridge], inputs: inputs, body: body)
    }
}

public extension View {
    // Construct the existing frozen modifier in the client, just as the
    // SDK convenience does. The provider supplies its graph witnesses.
    @_alwaysEmitIntoClient
    nonisolated func textRenderer<T: TextRenderer>(_ renderer: T) -> some View {
        modifier(_TextRendererViewModifier(renderer: renderer))
    }
}
