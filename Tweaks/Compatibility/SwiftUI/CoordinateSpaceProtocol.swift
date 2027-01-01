#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public protocol CoordinateSpaceProtocol {
    var coordinateSpace: CoordinateSpace { get }
}

public struct LocalCoordinateSpace: CoordinateSpaceProtocol, Equatable {
    public init() {}

    public var coordinateSpace: CoordinateSpace {
        .local
    }
}

public struct GlobalCoordinateSpace: CoordinateSpaceProtocol, Equatable {
    public init() {}

    public var coordinateSpace: CoordinateSpace {
        .global
    }
}

struct ScrollViewCoordinateSpaceToken: Hashable {
    let axis: Axis?
}

public struct NamedCoordinateSpace: CoordinateSpaceProtocol, Equatable {
    fileprivate let name: AnyHashable

    fileprivate init(name: AnyHashable) {
        self.name = name
    }

    public var coordinateSpace: CoordinateSpace {
        .named(name)
    }
}

public extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace {
    static var local: LocalCoordinateSpace {
        LocalCoordinateSpace()
    }
}

public extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace {
    static var global: GlobalCoordinateSpace {
        GlobalCoordinateSpace()
    }
}

public extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    static var scrollView: NamedCoordinateSpace {
        NamedCoordinateSpace(name: AnyHashable(ScrollViewCoordinateSpaceToken(axis: nil)))
    }

    static func scrollView(axis: Axis) -> NamedCoordinateSpace {
        NamedCoordinateSpace(name: AnyHashable(ScrollViewCoordinateSpaceToken(axis: axis)))
    }

    static func named<T: Hashable>(_ name: T) -> NamedCoordinateSpace {
        NamedCoordinateSpace(name: AnyHashable(name))
    }
}

public extension GeometryProxy {
    func frame<T: CoordinateSpaceProtocol>(in coordinateSpace: T) -> CGRect {
        frame(in: coordinateSpace.coordinateSpace)
    }

    func bounds(of coordinateSpace: NamedCoordinateSpace) -> CGRect? {
        nil
    }
}

public extension DragGesture {
    init<T: CoordinateSpaceProtocol>(minimumDistance: CGFloat = 10, coordinateSpace: T) {
        self.init(minimumDistance: minimumDistance, coordinateSpace: coordinateSpace.coordinateSpace)
    }
}

public extension SpatialTapGesture {
    init<T: CoordinateSpaceProtocol>(count: Int = 1, coordinateSpace: T) {
        self.init(count: count, coordinateSpace: coordinateSpace.coordinateSpace)
    }
}

public extension View {
    func coordinateSpace(_ name: NamedCoordinateSpace) -> some View {
        coordinateSpace(name: name.name).modifier(NamedGestureSpace(name: name.name))
    }

    func onTapGesture<T: CoordinateSpaceProtocol>(
        count: Int = 1,
        coordinateSpace: T,
        perform action: @escaping (CGPoint) -> Void
    ) -> some View {
        onTapGesture(count: count, coordinateSpace: coordinateSpace.coordinateSpace, perform: action)
    }

    func onContinuousHover<T: CoordinateSpaceProtocol>(
        coordinateSpace: T,
        perform action: @escaping (HoverPhase) -> Void
    ) -> some View {
        onContinuousHover(coordinateSpace: coordinateSpace.coordinateSpace, perform: action)
    }
}
