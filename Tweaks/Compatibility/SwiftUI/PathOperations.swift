import CoreGraphics
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public extension Path {
    func normalized(eoFill: Bool = true) -> Path {
        guard let normalized = cgPath.__normalized(eoFill: eoFill) else {
            return self
        }
        return Path(normalized)
    }

    // These small adapters are also used from client-emitted Shape factories.
    // Keep their public entry points for binary clients while serializing the
    // forwarding bodies so source clients need no private extension symbol.
    @_transparent
    func intersection(_ other: Path, eoFill: Bool = false) -> Path {
        guard let result = cgPath.__intersection(other: other.cgPath, eoFill: eoFill) else {
            return Path()
        }
        return Path(result)
    }

    @_transparent
    func union(_ other: Path, eoFill: Bool = false) -> Path {
        guard let merged = cgPath.__union(other: other.cgPath, eoFill: eoFill) else {
            return self
        }
        return Path(merged)
    }

    @_transparent
    func symmetricDifference(_ other: Path, eoFill: Bool = false) -> Path {
        Path(cgPath.symmetricDifference(other.cgPath, using: eoFill ? .evenOdd : .winding))
    }

    @_transparent
    func lineIntersection(_ other: Path, eoFill: Bool = false) -> Path {
        Path(cgPath.lineIntersection(other.cgPath, using: eoFill ? .evenOdd : .winding))
    }

    @_transparent
    func lineSubtraction(_ other: Path, eoFill: Bool = false) -> Path {
        Path(cgPath.lineSubtracting(other.cgPath, using: eoFill ? .evenOdd : .winding))
    }

    @_transparent
    func subtracting(_ other: Path, eoFill: Bool = false) -> Path {
        guard let difference = cgPath.__subtracting(other: other.cgPath, eoFill: eoFill) else {
            return self
        }
        return Path(difference)
    }
}
