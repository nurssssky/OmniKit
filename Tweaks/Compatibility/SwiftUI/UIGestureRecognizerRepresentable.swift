#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
import UIKit
#endif

public struct UIGestureRecognizerRepresentableContext<Representable: UIGestureRecognizerRepresentable> {
    public let coordinator: Representable.Coordinator
    public let converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter

    public init(coordinator: Representable.Coordinator, converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter) {
        self.coordinator = coordinator
        self.converter = converter
    }
}

@MainActor
public protocol UIGestureRecognizerRepresentable {
    associatedtype UIGestureRecognizerType: UIGestureRecognizer
    associatedtype Coordinator = Void
    typealias Context = UIGestureRecognizerRepresentableContext<Self>
    typealias CoordinateSpaceConverter = UIGestureRecognizerRepresentableCoordinateSpaceConverter

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator
    func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizerType
    func updateUIGestureRecognizer(_ recognizer: UIGestureRecognizerType, context: Context)
    func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizerType, context: Context)
}

public extension UIGestureRecognizerRepresentable {
    func updateUIGestureRecognizer(_ recognizer: UIGestureRecognizerType, context: Context) {}
    func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizerType, context: Context) {}
}

public extension UIGestureRecognizerRepresentable where Coordinator == Void {
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Void { () }
}

public extension View {
    func gesture<R: UIGestureRecognizerRepresentable>(_ representable: R) -> some View {
        background(GestureAttachment(representable: representable))
    }
}
