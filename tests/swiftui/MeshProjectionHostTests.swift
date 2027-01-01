import Foundation

// Host-only stand-ins for the ShapeStyle projection's inputs and output.
// The actual MeshGradient._apply body computes the axis, color interpolation
// and stops; these types just capture the result for deterministic tests.
struct EnvironmentValues {}
enum UnitPoint: Equatable { case leading, trailing, top, bottom }

struct Color: Equatable, ShapeStyle {
    enum RGBColorSpace { case sRGB }
    struct Resolved {
        let red: Float, green: Float, blue: Float, opacity: Float
    }
    let red: Double, green: Double, blue: Double, opacity: Double

    init(_ colorSpace: RGBColorSpace, red: Double, green: Double, blue: Double, opacity: Double) {
        self.red = red; self.green = green; self.blue = blue; self.opacity = opacity
    }

    func _apply(to shape: inout _ShapeStyle_Shape) { shape.output = .solid(self) }
}

struct Gradient: Equatable {
    struct Stop: Equatable { let color: Color; let location: CGFloat }
    let stops: [Stop]
}

struct LinearGradient: ShapeStyle {
    let gradient: Gradient
    let startPoint: UnitPoint
    let endPoint: UnitPoint

    func _apply(to shape: inout _ShapeStyle_Shape) {
        shape.output = .gradient(gradient, startPoint, endPoint)
    }
}

enum Output: Equatable {
    case solid(Color)
    case gradient(Gradient, UnitPoint, UnitPoint)
}

struct _ShapeStyle_Shape {
    var environment = EnvironmentValues()
    var output: Output?
}

protocol ShapeStyle {
    func _apply(to shape: inout _ShapeStyle_Shape)
}

struct Bezier { let position: SIMD2<Float> }
enum Locations { case points([SIMD2<Float>]); case bezierPoints([Bezier]) }

@main
struct MeshProjectionHostTests {
    private static let clear = Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 0)

    private static func require(_ condition: @autoclosure () -> Bool, _ why: String) {
        guard condition() else { print("MESH_PROJECTION_FAIL: \(why)"); exit(1) }
    }

    private static func rgba(_ r: Float, _ g: Float, _ b: Float, _ a: Float) -> Color.Resolved {
        Color.Resolved(red: r, green: g, blue: b, opacity: a)
    }

    private static func grid(_ width: Int, _ height: Int) -> [SIMD2<Float>] {
        (0..<(width * height)).map {
            SIMD2(Float($0 % width) / Float(width - 1), Float($0 / width) / Float(height - 1))
        }
    }

    private static func project(_ width: Int, _ height: Int, _ colors: [Color.Resolved]) -> Output {
        var shape = _ShapeStyle_Shape()
        MeshGradientHost(width: width, height: height, locations: .points(grid(width,height)),
                         background: clear, values: colors)._apply(to: &shape)
        return shape.output!
    }

    private static func near(_ x: Double, _ y: Double) -> Bool { abs(x - y) <= 1e-6 }

    static func main() {
        let opaque = [rgba(1,0,0,1), rgba(0,1,0,1), rgba(0,0,1,1)]
        let hiddenHues = [rgba(1,0,0,0), rgba(0,1,0,0), rgba(0,0,1,0)]
        let hiddenBlack = Array(repeating: rgba(0,0,0,0), count: 3)

        let projected = project(3,3,opaque + opaque + hiddenHues)
        require(projected == project(3,3,opaque + opaque + hiddenBlack),
                "changing only alpha-zero RGB changed the visible projected stop")
        guard case let .gradient(gradient, start, end) = projected else { fatalError("gradient") }
        require(start == .leading && end == .trailing && gradient.stops.count == 3,
                "expected horizontal projection")
        for (i, stop) in gradient.stops.enumerated() {
            require(near(stop.color.red, Double(opaque[i].red)) &&
                    near(stop.color.green, Double(opaque[i].green)) &&
                    near(stop.color.blue, Double(opaque[i].blue)) &&
                    near(stop.color.opacity, 2.0/3) && near(Double(stop.location), Double(i)/2),
                    "wrong projected hue, alpha or position")
        }
        require(project(3,2,opaque + hiddenHues) == project(3,2,opaque + hiddenBlack),
                "changing only alpha-zero RGB changed the selected projection axis")

        // Two opaque rows, then a half-blue row and an invisible row:
        // the first projected stop is (2 red + .5 blue) / 2.5 total alpha.
        let alternating = [rgba(1,0,0,1), rgba(0,1,0,1), rgba(1,0,0,1), rgba(0,1,0,1)]
        let halfBlue = Array(repeating: rgba(0,0,1,0.5), count: 4)
        let zero = Array(repeating: rgba(1,1,1,0), count: 4)
        guard case let .gradient(weighted, weightedStart, _) =
                project(4,4,alternating + alternating + halfBlue + zero) else {
            fatalError("weighted gradient")
        }
        let first = weighted.stops[0].color
        require(weightedStart == .leading && near(first.red, 0.8) && near(first.green, 0) &&
                near(first.blue, 0.2) && near(first.opacity, 0.625),
                "wrong alpha-weighted projected color")

        // Same opacity clamp used by direct rasterization; clear stays clear.
        let outOfRange = [rgba(1,0,0,2), rgba(0,1,0,-1), rgba(0,0,1,3)]
        require(project(3,2,outOfRange + outOfRange) == project(3,2,
                [rgba(1,0,0,1), rgba(0,1,0,0), rgba(0,0,1,1)] +
                [rgba(1,0,0,1), rgba(0,1,0,0), rgba(0,0,1,1)]), "opacity clamp mismatch")
        guard case let .gradient(transparent, _, _) =
                project(3,2,hiddenHues + hiddenHues) else { fatalError("clear gradient") }
        require(transparent.stops.allSatisfy { $0.color == clear },
                "zero alpha must not retain visible RGB")

        // Opaque gradient uses the same horizontal axis and unchanged colors.
        guard case let .gradient(opaqueGradient, opaqueStart, opaqueEnd) =
                project(3,2,opaque + opaque) else { fatalError("opaque gradient") }
        require(opaqueStart == .leading && opaqueEnd == .trailing, "opaque axis changed")
        for (i, stop) in opaqueGradient.stops.enumerated() {
            require(stop.color == Color(.sRGB, red: Double(opaque[i].red),
                                       green: Double(opaque[i].green), blue: Double(opaque[i].blue), opacity: 1) &&
                    near(Double(stop.location), Double(i)/2), "opaque stops changed")
        }
        print("MESH_PROJECTION_HOST_PASS invisibleRGB=ignored axis=invariant alpha=weighted zero=clear opacity=clamped opaque=unchanged")
    }
}
