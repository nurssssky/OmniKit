import SwiftUI
import UIKit

public struct ScrollGeometry: Equatable, Sendable {
    public var contentOffset: CGPoint
    public var contentSize: CGSize
    public var contentInsets: EdgeInsets
    public var containerSize: CGSize

    public init(contentOffset: CGPoint, contentSize: CGSize, contentInsets: EdgeInsets, containerSize: CGSize) {
        self.contentOffset = contentOffset
        self.contentSize = contentSize
        self.contentInsets = contentInsets
        self.containerSize = containerSize
    }

    public var bounds: CGRect {
        CGRect(origin: contentOffset, size: containerSize)
    }

    public var visibleRect: CGRect {
        let visible = bounds.intersection(CGRect(origin: .zero, size: contentSize))
        return visible.isNull ? .zero : visible
    }

    @MainActor
    init(_ view: UIScrollView) {
        let insets = view.adjustedContentInset
        let rtl = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        self.init(contentOffset: view.contentOffset, contentSize: view.contentSize,
                  contentInsets: EdgeInsets(top: insets.top, leading: rtl ? insets.right : insets.left,
                                            bottom: insets.bottom, trailing: rtl ? insets.left : insets.right),
                  containerSize: view.bounds.size)
    }
}

public extension View {
    func onScrollGeometryChange<T: Equatable>(
        for type: T.Type, of transform: @escaping (ScrollGeometry) -> T, action: @escaping (T, T) -> Void
    ) -> some View {
        background(ScrollAttachment(initial: Optional<T>.none, observesChanges: true) { scroll, _, previous in
            let next = transform(ScrollGeometry(scroll))
            let old = previous
            previous = .some(next)
            if let old, old != next { action(old, next) }
        })
    }
}
