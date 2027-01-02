import Foundation

// Host-only stand-ins for the SwiftUI values and callbacks used by the
// production Layout. The compiler joins this fixture to PresentationSizing
// and the private PresentationLayout declaration in a single source file.
public struct ProposedViewSize: Equatable {
    public var width: CGFloat?
    public var height: CGFloat?
    public static let unspecified = Self(width: nil, height: nil)
    public init(width: CGFloat?, height: CGFloat?) { self.width = width; self.height = height }
    public init(_ size: CGSize) { width = size.width; height = size.height }
}

struct UnitPoint {
    static let center = Self()
}

public struct LayoutSubview {
    let measure: (ProposedViewSize) -> CGSize
    let position: (CGPoint, ProposedViewSize) -> Void
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { measure(proposal) }
    func place(at point: CGPoint, anchor: UnitPoint, proposal: ProposedViewSize) { position(point, proposal) }
}

protocol Layout {
    typealias Subviews = [LayoutSubview]
}

private struct FixedProposal: PresentationSizing {
    let proposal: ProposedViewSize

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        proposal
    }
}

@main
struct PresentationLayoutHostTests {
    static func main() {
        var assertions = 0, failures = 0
        func check(_ condition: Bool, _ label: String) {
            assertions += 1
            if !condition { failures += 1; print("PRESENTATION_LAYOUT_DEFECT: \(label)") }
        }

        // Wrap into additional rows when horizontal space is constrained,
        // or additional columns when vertical space is constrained.
        var measured: [ProposedViewSize] = []
        var placed: [ProposedViewSize] = []
        var points: [CGPoint] = []
        let subviews = [LayoutSubview(measure: { proposal in
            measured.append(proposal)
            let width = proposal.width ?? 800
            let height = proposal.height ?? ceil(800 / max(1, width)) * 20
            return CGSize(width: proposal.width ?? ceil(800 / max(1, height)) * 20, height: height)
        }, position: { point, proposal in
            placed.append(proposal)
            points.append(point)
        })]

        func exercise<Sizing: PresentationSizing>(_ sizing: Sizing,
                                                  offered: ProposedViewSize,
                                                  expected: CGSize,
                                                  measurements: [ProposedViewSize],
                                                  label: String) {
            measured = []
            placed = []
            points = []
            let layout = PresentationLayout(sizing: sizing)
            var cache = layout.makeCache(subviews: subviews)
            let size = layout.sizeThatFits(proposal: offered, subviews: subviews, cache: &cache)
            check(size == expected, "\(label) size \(size) != \(expected)")
            check(measured == measurements, "\(label) measurements \(measured) != \(measurements)")
            check(cache.placed == nil, "\(label) probe mutated the placement cache")
            layout.placeSubviews(in: CGRect(origin: CGPoint(x: 10, y: 7), size: size),
                                 proposal: offered, subviews: subviews, cache: &cache)
            check(placed == [ProposedViewSize(expected)], "\(label) placement proposal \(placed)")
            check(points == [CGPoint(x: 10 + expected.width / 2, y: 7 + expected.height / 2)],
                  "\(label) placement point \(points)")
            check(cache.placed == expected, "\(label) placement cache")
        }

        let wide = FixedProposal(proposal: .init(width: 800, height: nil))
        exercise(wide, offered: .init(width: 300, height: nil),
                 expected: CGSize(width: 300, height: 60),
                 measurements: [.init(width: 300, height: nil)], label: "width-dependent ideal height")
        exercise(wide, offered: .init(width: nil, height: 100),
                 expected: CGSize(width: 800, height: 20),
                 measurements: [.init(width: 800, height: nil)], label: "unbounded width")
        exercise(wide, offered: .init(width: 900, height: 100),
                 expected: CGSize(width: 800, height: 20),
                 measurements: [.init(width: 800, height: nil)], label: "within host width")

        let tall = FixedProposal(proposal: .init(width: nil, height: 800))
        exercise(tall, offered: .init(width: nil, height: 300),
                 expected: CGSize(width: 60, height: 300),
                 measurements: [.init(width: nil, height: 300)], label: "height-dependent ideal width")
        let fixed = FixedProposal(proposal: .init(width: 800, height: 600))
        exercise(fixed, offered: .init(width: 300, height: 200),
                 expected: CGSize(width: 300, height: 200),
                 measurements: [.init(width: 300, height: 200)], label: "both explicit axes limited")
        exercise(FormPresentationSizing(), offered: .init(width: 300, height: 200),
                 expected: CGSize(width: 300, height: 200),
                 measurements: [.init(width: 300, height: 200)], label: "form within host")
        exercise(PagePresentationSizing(), offered: .init(width: 300, height: nil),
                 expected: CGSize(width: 300, height: 60),
                 measurements: [.init(width: 300, height: nil)], label: "page ideal height")

        // Unspecified axes that aren't constrained stay explicit ideal probes.
        let ideal = FixedProposal(proposal: .unspecified)
        exercise(ideal, offered: .unspecified,
                 expected: CGSize(width: 800, height: 20),
                 measurements: [.unspecified], label: "both ideal axes")
        exercise(FittedPresentationSizing.fitted, offered: .unspecified,
                 expected: CGSize(width: 800, height: 20),
                 measurements: [.unspecified], label: "plain fitted measures once")

        // A fitted child can overflow an initially unspecified axis. Merely
        // clipping its ideal rectangle would keep the height of a one-line
        // layout even though placement must wrap at the host width.
        let fitted = FittedPresentationSizing.fitted
        exercise(fitted, offered: .init(width: 300, height: nil),
                 expected: CGSize(width: 300, height: 60),
                 measurements: [.unspecified, .init(width: 300, height: nil)],
                 label: "fit wraps to constrained width")
        exercise(fitted, offered: .init(width: nil, height: 10),
                 expected: CGSize(width: 1600, height: 10),
                 measurements: [.unspecified, .init(width: nil, height: 10)],
                 label: "fit wraps to constrained height")
        exercise(fitted, offered: .init(width: 300, height: 50),
                 expected: CGSize(width: 300, height: 50),
                 measurements: [.unspecified, .init(width: 300, height: nil)],
                 label: "wrapped height still bounded by host")
        exercise(fitted, offered: .init(width: 800, height: 200),
                 expected: CGSize(width: 800, height: 20), measurements: [.unspecified],
                 label: "fitting ideal size measures only once")

        // A 2:1 aspect-fit child can return a smaller height when both
        // natural dimensions exceed the host. Do not force both host limits.
        var imageProposals: [ProposedViewSize] = []
        let image = [LayoutSubview(measure: { p in
            imageProposals.append(p)
            let scale = min(1, min((p.width ?? 800) / 800, (p.height ?? 400) / 400))
            return CGSize(width: 800 * scale, height: 400 * scale)
        }, position: { _, _ in })]
        let imageLayout = PresentationLayout(sizing: fitted)
        var imageCache = imageLayout.makeCache(subviews: image)
        let imageHost = ProposedViewSize(width: 300, height: 300)
        check(imageLayout.sizeThatFits(proposal: imageHost, subviews: image, cache: &imageCache)
              == CGSize(width: 300, height: 150), "aspect-fit reports the child's constrained size")
        check(imageProposals == [.unspecified, imageHost], "both oversized axes remeasured together")

        // A horizontally sticky fitted layout must remeasure the other
        // dimension at its retained width rather than freeze the ideal
        // height measured at a narrower intrinsic width.
        var wrappingMeasurements: [ProposedViewSize] = []
        let wrapping = [LayoutSubview(measure: { proposal in
            wrappingMeasurements.append(proposal)
            let width = proposal.width ?? 340
            return CGSize(width: width, height: proposal.height ?? ceil(800 / width) * 20)
        }, position: { _, _ in })]
        let fittedSticky = PresentationLayout(sizing: FittedPresentationSizing.fitted.sticky(horizontal: true))
        var fittedCache = fittedSticky.makeCache(subviews: wrapping)
        fittedSticky.placeSubviews(in: CGRect(x: 0, y: 0, width: 500, height: 80),
                                   proposal: .unspecified, subviews: wrapping, cache: &fittedCache)
        let fittedSize = fittedSticky.sizeThatFits(proposal: .init(width: 800, height: 600),
                                                  subviews: wrapping, cache: &fittedCache)
        check(fittedSize == CGSize(width: 500, height: 40), "fitted horizontal sticky wrapping height")
        check(wrappingMeasurements == [.unspecified, .init(width: 500, height: nil)],
              "fitted horizontal sticky measures height at retained width")

        let stickyLayout = PresentationLayout(sizing: FixedProposal(proposal: .init(width: 100, height: nil))
            .sticky(horizontal: true))
        var cache = stickyLayout.makeCache(subviews: subviews)
        let oldSize = CGSize(width: 650, height: 40)
        stickyLayout.placeSubviews(in: CGRect(origin: .zero, size: oldSize),
                                   proposal: .unspecified, subviews: subviews, cache: &cache)
        stickyLayout.updateCache(&cache, subviews: subviews)
        check(cache.placed == oldSize, "nonempty update lost placement")
        check(stickyLayout.sizeThatFits(proposal: .init(width: 300, height: 100),
                                        subviews: subviews, cache: &cache) == CGSize(width: 300, height: 60),
              "sticky width still limited by host before content measurement")
        check(cache.placed == oldSize, "sticky probe lost placement")
        stickyLayout.updateCache(&cache, subviews: [])
        check(cache.placed == nil, "empty update retained placement")
        check(stickyLayout.sizeThatFits(proposal: .unspecified, subviews: [], cache: &cache) == .zero,
              "empty layout size")

        guard failures == 0 else {
            print("PRESENTATION_LAYOUT_HOST_FAIL failures=\(failures)/\(assertions)")
            exit(1)
        }
        print("PRESENTATION_LAYOUT_HOST_PASS assertions=\(assertions) explicit_axes=bounded_before_measurement sticky=host_bounded")
    }
}
