import Foundation
import GestureConverterHost

@main
struct GestureConverterHostClient {
    @MainActor static func main() {
        var cases = 0
        let fixture = GestureConverterFixture(pan: true)
        let converter = fixture.converter
        // Explicit sample positions distinguish local forwarding from global
        // forwarding, and distinguish translation from velocity.
        precondition(converter.localLocation == CGPoint(x: 88, y: 177)); cases += 1
        precondition(converter.localVelocity == CGPoint(x: 7, y: -8)); cases += 1
        precondition(converter.localTranslation == CGPoint(x: -3, y: 4)); cases += 1
        precondition(converter.location(in: .global) == CGPoint(x: 100, y: 200)); cases += 1
        precondition(converter.velocity(in: .global) == CGPoint(x: 97, y: -11)); cases += 1
        precondition(converter.translation(in: .global) == CGPoint(x: -31, y: 42)); cases += 1
        precondition(converter.localLocation == converter.location(in: .local)); cases += 1
        precondition(converter.localVelocity == converter.velocity(in: .local)); cases += 1
        precondition(converter.localTranslation == converter.translation(in: .local)); cases += 1
        let other = GestureConverterFixture(pan: false)
        let nonPan = other.converter
        precondition(nonPan.localLocation == CGPoint(x: 88, y: 177)); cases += 1
        precondition(nonPan.localVelocity == nil); cases += 1
        precondition(nonPan.localTranslation == nil); cases += 1
        fixture.releaseRecognizer()
        precondition(converter.localLocation == .zero); cases += 1
        precondition(converter.localVelocity == nil); cases += 1
        precondition(converter.localTranslation == nil); cases += 1
        withExtendedLifetime((fixture, other)) {}
        print("GESTURE_CONVERTER_HOST_PASS cases=\(cases) local-forwarding=3 optional-nil=preserved model=geometry-only")
    }
}
