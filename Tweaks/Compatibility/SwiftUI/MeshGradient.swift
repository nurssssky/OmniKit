import SwiftUI

public struct MeshGradient: ShapeStyle, Equatable, View {
    public enum Locations: Equatable, Sendable {
        case points([SIMD2<Float>])
        case bezierPoints([BezierPoint])
    }

    public enum Colors: Equatable {
        case colors([Color])
        case resolvedColors([Color.Resolved])
    }

    @frozen
    public struct BezierPoint: Equatable, Sendable {
        public var position: SIMD2<Float>
        public var leadingControlPoint: SIMD2<Float>
        public var topControlPoint: SIMD2<Float>
        public var trailingControlPoint: SIMD2<Float>
        public var bottomControlPoint: SIMD2<Float>

        @_alwaysEmitIntoClient
        public init(position: SIMD2<Float>, leadingControlPoint: SIMD2<Float>,
                    topControlPoint: SIMD2<Float>, trailingControlPoint: SIMD2<Float>,
                    bottomControlPoint: SIMD2<Float>) {
            self.position = position
            self.leadingControlPoint = leadingControlPoint
            self.topControlPoint = topControlPoint
            self.trailingControlPoint = trailingControlPoint
            self.bottomControlPoint = bottomControlPoint
        }
    }

    public var width: Int
    public var height: Int
    public var locations: Locations
    public var colors: Colors
    public var background: Color
    public var smoothsColors: Bool
    public var colorSpace: Gradient.ColorSpace

    public init(width: Int, height: Int, locations: Locations, colors: Colors,
                background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.width = width
        self.height = height
        self.locations = locations
        self.colors = colors
        self.background = background
        self.smoothsColors = smoothsColors
        self.colorSpace = colorSpace
    }

    // The public convenience initializers are client-emitted. Keep the
    // locations/colors initializer as the single stored-value entry point.
    @_alwaysEmitIntoClient
    public init(width: Int, height: Int, points: [SIMD2<Float>], colors: [Color],
                background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .points(points), colors: .colors(colors),
                  background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    @_alwaysEmitIntoClient
    public init(width: Int, height: Int, points: [SIMD2<Float>], resolvedColors: [Color.Resolved],
                background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .points(points), colors: .resolvedColors(resolvedColors),
                  background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    @_alwaysEmitIntoClient
    public init(width: Int, height: Int, bezierPoints: [BezierPoint], colors: [Color],
                background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .bezierPoints(bezierPoints), colors: .colors(colors),
                  background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    @_alwaysEmitIntoClient
    public init(width: Int, height: Int, bezierPoints: [BezierPoint], resolvedColors: [Color.Resolved],
                background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .bezierPoints(bezierPoints),
                  colors: .resolvedColors(resolvedColors),
                  background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    func resolved(in environment: EnvironmentValues) -> [Color.Resolved]? {
        // Bound both the vertex storage and the work per render. Check each
        // dimension before multiplying, even if an SDK client mutates it.
        guard width >= 2, height >= 2, width <= 4096 / height else { return nil }
        let count = width * height
        func finite(_ point: SIMD2<Float>) -> Bool { point.x.isFinite && point.y.isFinite }
        switch locations {
        case let .points(points):
            guard points.count == count, points.allSatisfy(finite) else { return nil }
        case let .bezierPoints(points):
            guard points.count == count, points.allSatisfy({
                finite($0.position) && finite($0.leadingControlPoint) && finite($0.topControlPoint)
                    && finite($0.trailingControlPoint) && finite($0.bottomControlPoint)
            }) else { return nil }
        }
        let values: [Color.Resolved]
        switch colors {
        case let .colors(colors):
            guard colors.count == count else { return nil }
            values = colors.map { $0.resolve(in: environment) }
        case let .resolvedColors(colors):
            guard colors.count == count else { return nil }
            values = colors
        }
        guard values.allSatisfy({
            $0.linearRed.isFinite && $0.linearGreen.isFinite && $0.linearBlue.isFinite && $0.opacity.isFinite
        }) else { return nil }
        return values
    }

    // The iOS 16 ShapeStyle resolver sees no destination bounds. Project
    // onto the axis with greater color variation for generic shape fills.
    // Direct MeshGradient views use the two-dimensional software renderer.
    public func _apply(to shape: inout _ShapeStyle_Shape) {
        let environment = Mirror(reflecting: shape).descendant("environment") as? EnvironmentValues
        guard let values = resolved(in: environment ?? EnvironmentValues()) else {
            background._apply(to: &shape)
            return
        }
        // Match the raster path's premultiplied device-space colors.
        // RGB at zero opacity must not affect the projected axis or stop hue.
        let colors = values.map { value -> SIMD4<Float> in
            let alpha = max(0, min(1, value.opacity))
            return SIMD4(value.red, value.green, value.blue, 1) * alpha
        }
        func difference(_ lhs: Int, _ rhs: Int) -> Float {
            let d = colors[lhs] - colors[rhs]
            return (d * d).sum()
        }
        var alongX: Float = 0
        var alongY: Float = 0
        for index in colors.indices {
            if index % width != 0 { alongX += difference(index, index - 1) }
            if index >= width { alongY += difference(index, index - width) }
        }
        let horizontal = alongX >= alongY
        let count = horizontal ? width : height
        let samples = horizontal ? height : width
        var stops: [Gradient.Stop] = []
        for i in 0..<count {
            var value = SIMD4<Float>.zero
            var location: Float = 0
            for j in 0..<samples {
                let index = horizontal ? i + width * j : j + width * i
                value += colors[index]
                let position: SIMD2<Float>
                switch locations {
                case let .points(points): position = points[index]
                case let .bezierPoints(points): position = points[index].position
                }
                location += horizontal ? position.x : position.y
            }
            value /= Float(samples)
            location /= Float(samples)
            guard location.isFinite else { background._apply(to: &shape); return }
            let alpha = value.w
            let rgb = alpha > 0 ? SIMD3(value.x, value.y, value.z) / alpha : .zero
            let color = Color(.sRGB, red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z),
                              opacity: Double(alpha))
            stops.append(Gradient.Stop(color: color, location: CGFloat(max(0, min(1, location)))))
        }
        let gradient = Gradient(stops: stops.sorted { $0.location < $1.location })
        // SwiftUI 16 exposes LinearGradient's implementation only through
        // the ShapeStyle witness. A direct call selects the empty default.
        let style: any ShapeStyle = LinearGradient(gradient: gradient, startPoint: horizontal ? .leading : .top,
                                                    endPoint: horizontal ? .trailing : .bottom)
        style._apply(to: &shape)
    }

    public typealias Body = _ShapeView<Rectangle, MeshGradient>
    private var raster: MeshImage { MeshImage(gradient: self) }

    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        MeshImage._makeView(view: view[\.raster], inputs: inputs)
    }

    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        MeshImage._makeViewList(view: view[\.raster], inputs: inputs)
    }

    public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { 1 }
}

private struct MeshImage: View {
    let gradient: MeshGradient
    @Environment(\.self) private var environment

    var body: some View {
        if let image = gradient.image(in: environment) {
            Image(decorative: image, scale: 1).resizable().interpolation(.high)
                .background(gradient.background)
        } else {
            gradient.background
        }
    }
}
