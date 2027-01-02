import Foundation
import SwiftUI
import MeshAPIProvider

// Separate client verifies exactly the public construction APIs that the
// native documentation exposes; no declaration is synthesized in the fixture.
@main
enum MeshAPIHostClient {
    // A client cannot rely on nonfrozen library enums' implicit
    // Sendable synthesis. Require the documented checked conformance.
    static func transferable<T: Sendable>(_ value: T) -> T { value }

    static func main() {
        var count = 0
        var failed: [String] = []
        func check(_ condition: Bool, _ defect: String) {
            count += 1
            if !condition { failed.append(defect) }
        }

        let points: [SIMD2<Float>] = [[0,0], [1,0], [0,1], [1,1]]
        let control = MeshGradient.BezierPoint(position: [0.1,0.2], leadingControlPoint: [-0.3,0.4],
                                               topControlPoint: [0.5,-0.6], trailingControlPoint: [0.7,0.8],
                                               bottomControlPoint: [0.9,1.2])
        check(control.position == [0.1,0.2], "position")
        check(control.leadingControlPoint == [-0.3,0.4], "leading control")
        check(control.topControlPoint == [0.5,-0.6], "top control")
        check(control.trailingControlPoint == [0.7,0.8], "trailing control")
        check(control.bottomControlPoint == [0.9,1.2], "bottom control")
        var copy = control
        copy.topControlPoint = .zero
        check(copy != control && control.topControlPoint == [0.5,-0.6], "independent vertex")
        let controls = [control, copy, control, copy]
        let inferredPoints = transferable(MeshGradient.Locations.points(points))
        let explicitPoints = transferable(MeshGradient.Locations.bezierPoints(controls))
        check(inferredPoints == .points(points), "transferable implicit locations")
        check(explicitPoints == .bezierPoints(controls), "transferable explicit locations")
        let colors: [Color] = [.red,.green,.blue,.white]
        let resolved = [0, 0.25, 0.5, 1].map { Color.Resolved(red: $0) }
        let defaults: [(MeshGradient, MeshGradient)] = [
            (MeshGradient(width: 2, height: 2, points: points, colors: colors),
             MeshGradient(width: 2, height: 2, locations: .points(points), colors: .colors(colors))),
            (MeshGradient(width: 2, height: 2, points: points, resolvedColors: resolved),
             MeshGradient(width: 2, height: 2, locations: .points(points), colors: .resolvedColors(resolved))),
            (MeshGradient(width: 2, height: 2, bezierPoints: controls, colors: colors),
             MeshGradient(width: 2, height: 2, locations: .bezierPoints(controls), colors: .colors(colors))),
            (MeshGradient(width: 2, height: 2, bezierPoints: controls, resolvedColors: resolved),
             MeshGradient(width: 2, height: 2, locations: .bezierPoints(controls), colors: .resolvedColors(resolved)))
        ]
        for (inferred, designated) in defaults {
            check(inferred == designated, "default convenience delegates identically")
            check(inferred.width == 2 && inferred.height == 2, "dimensions retained")
            check(inferred.background == .clear && inferred.smoothsColors && inferred.colorSpace == .device,
                  "documented defaults")
        }
        let explicit = [
            MeshGradient(width: 2, height: 2, points: points, colors: colors,
                         background: .green, smoothsColors: false, colorSpace: .perceptual),
            MeshGradient(width: 2, height: 2, points: points, resolvedColors: resolved,
                         background: .green, smoothsColors: false, colorSpace: .perceptual),
            MeshGradient(width: 2, height: 2, bezierPoints: controls, colors: colors,
                         background: .green, smoothsColors: false, colorSpace: .perceptual),
            MeshGradient(width: 2, height: 2, bezierPoints: controls, resolvedColors: resolved,
                         background: .green, smoothsColors: false, colorSpace: .perceptual)
        ]
        for (provided, (_, designated)) in zip(explicit, defaults) {
            var expected = designated
            expected.background = .green
            expected.smoothsColors = false
            expected.colorSpace = .perceptual
            check(provided == expected, "explicit values forwarded")
            check(provided != designated && designated.background == .clear, "mesh copy independent")
        }
        if failed.isEmpty {
            print("MESH_API_HOST_PASS initializers=5 assertions=\(count)")
        } else {
            for defect in failed { print("FAIL: \(defect)") }
            print("MESH_API_HOST_FAIL \(failed.count)/\(count)")
            exit(1)
        }
    }
}
