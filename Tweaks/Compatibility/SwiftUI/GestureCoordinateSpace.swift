import SwiftUI
import UIKit

// The converter can outlive the representable (a coordinator can keep it).
// Retain the identity of the space, never a hosting view or a recognizer.
final class GestureSpace {
    weak var marker: UIView?
    weak var recognizer: UIGestureRecognizer?
    var names: [AnyHashable: GestureSpace] = [:]

    @MainActor
    func view(for space: CoordinateSpace) -> UIView? {
        guard case let .named(name) = space else { return space.isGlobal ? nil : marker }
        if let scroll = name.base as? ScrollViewCoordinateSpaceToken {
            var parent = marker?.superview
            while let view = parent {
                if let candidate = view as? UIScrollView {
                    // Raw content size alone can select the wrong ancestor:
                    // adjusted insets contribute to the available scroll range.
                    guard let axis = scroll.axis else { return candidate }
                    let inset = candidate.adjustedContentInset
                    switch axis {
                    case .horizontal where candidate.alwaysBounceHorizontal ||
                        candidate.contentSize.width + inset.left + inset.right > candidate.bounds.width:
                        return candidate
                    case .vertical where candidate.alwaysBounceVertical ||
                        candidate.contentSize.height + inset.top + inset.bottom > candidate.bounds.height:
                        return candidate
                    default: break
                    }
                }
                parent = view.superview
            }
        }
        return names[name]?.marker ?? marker
    }
}

private struct GestureSpaceNames: EnvironmentKey {
    static let defaultValue: [AnyHashable: GestureSpace] = [:]
}

extension EnvironmentValues {
    var gestureSpaces: [AnyHashable: GestureSpace] {
        get { self[GestureSpaceNames.self] }
        set { self[GestureSpaceNames.self] = newValue }
    }
}

private struct CoordinateMarker: UIViewRepresentable {
    let space: GestureSpace

    func makeUIView(context: Context) -> UIView {
        let marker = UIView()
        marker.isUserInteractionEnabled = false
        marker.accessibilityElementsHidden = true
        space.marker = marker
        return marker
    }

    func updateUIView(_ uiView: UIView, context: Context) { space.marker = uiView }
}

struct NamedGestureSpace: ViewModifier {
    let name: AnyHashable
    @State private var space = GestureSpace()

    func body(content: Content) -> some View {
        content
            .transformEnvironment(\.gestureSpaces) { $0[name] = space }
            .background(CoordinateMarker(space: space))
    }
}

public struct UIGestureRecognizerRepresentableCoordinateSpaceConverter {
    let space: GestureSpace

    // Modern SDK clients emit these accessors locally. Keep the forwarding
    // conveniences available without adding package runtime exports.
    @_alwaysEmitIntoClient
    @MainActor
    public var localLocation: CGPoint { location(in: .local) }

    @_alwaysEmitIntoClient
    @MainActor
    public var localTranslation: CGPoint? { translation(in: .local) }

    @_alwaysEmitIntoClient
    @MainActor
    public var localVelocity: CGPoint? { velocity(in: .local) }

    @MainActor
    public func convert<S: CoordinateSpaceProtocol>(globalPoint: CGPoint, to coordinateSpace: S) -> CGPoint {
        guard let view = space.view(for: coordinateSpace.coordinateSpace) else { return globalPoint }
        let point = view.convert(globalPoint, from: nil)
        return CGPoint(x: point.x - view.bounds.minX, y: point.y - view.bounds.minY)
    }

    @MainActor
    public func location<S: CoordinateSpaceProtocol>(in coordinateSpace: S) -> CGPoint {
        guard let recognizer = space.recognizer else { return .zero }
        return convert(globalPoint: recognizer.location(in: nil), to: coordinateSpace)
    }

    @MainActor
    public func velocity<S: CoordinateSpaceProtocol>(in coordinateSpace: S) -> CGPoint? {
        (space.recognizer as? UIPanGestureRecognizer)?.velocity(in: space.view(for: coordinateSpace.coordinateSpace))
    }

    @MainActor
    public func translation<S: CoordinateSpaceProtocol>(in coordinateSpace: S) -> CGPoint? {
        (space.recognizer as? UIPanGestureRecognizer)?.translation(in: space.view(for: coordinateSpace.coordinateSpace))
    }
}
