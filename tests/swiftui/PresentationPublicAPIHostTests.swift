import Foundation
import SwiftUI

// Independently compiled client: the host module contains the real sizing
// strategies. HostPresentationFixture only creates/invalidates the root and
// context, which intentionally have no public initializers in the SDK.
@main
struct PresentationPublicAPIHostTests {
    static func main() {
        var assertions = 0, failures = 0
        func check(_ condition: Bool, _ label: String) {
            assertions += 1
            if !condition { failures += 1; print("PRESENTATION_PUBLIC_API_DEFECT: \(label)") }
        }

        var measured: [ProposedViewSize] = []
        let root = HostPresentationFixture.root { proposal in
            measured.append(proposal)
            return CGSize(width: proposal.width ?? 340, height: proposal.height ?? 200)
        }
        let offered = ProposedViewSize(width: 800, height: 600)
        let fresh = HostPresentationFixture.context(available: offered, previous: nil)
        let later = HostPresentationFixture.context(available: offered,
                                                    previous: CGSize(width: 500, height: 450))
        func inspect<S: PresentationSizing>(_ sizing: S,
                                            _ context: PresentationSizingContext,
                                            _ expected: ProposedViewSize,
                                            _ measurements: [ProposedViewSize],
                                            _ label: String) {
            measured.removeAll()
            let actual = sizing.proposedSize(for: root, context: context)
            check(actual == expected, "\(label) proposal \(actual) != \(expected)")
            check(measured == measurements, "\(label) measured \(measured) != \(measurements)")
        }

        // Apple documents the fitted presentation as proposing nil in both
        // dimensions. The presentation performs the content measurement, not
        // this sizing strategy fixing the result of a preflight measurement.
        inspect(.fitted, fresh, .unspecified, [], "plain fitted")
        inspect(.fitted, later, .unspecified, [], "fitted despite previous size")
        inspect(.form, fresh, .init(width: 540, height: 600), [], "form")
        inspect(.automatic, fresh, .init(width: 540, height: 600), [], "automatic")
        inspect(.page, fresh, .init(width: 768, height: 600), [], "page")

        // Composing a sticky or fitted modifier must leave the other axis at
        // its original ideal-size proposal rather than converting it to an
        // independently fixed size before the layout runs.
        inspect(.fitted.sticky(horizontal: true), fresh, .unspecified, [],
                "first sticky fitted")
        inspect(.fitted.sticky(horizontal: true), later,
                .init(width: 500, height: nil), [.unspecified], "horizontal sticky")
        inspect(.fitted.sticky(vertical: true), later,
                .init(width: nil, height: 450), [.unspecified], "vertical sticky")
        inspect(.fitted.sticky(horizontal: true, vertical: true), later,
                .init(width: 500, height: 450), [.unspecified], "both sticky")
        inspect(.fitted.sticky(), later, .unspecified, [], "default sticky flags")
        inspect(.fitted.fitted(horizontal: true, vertical: false), fresh,
                .init(width: 340, height: nil), [.unspecified], "horizontal fitted")
        inspect(.fitted.fitted(horizontal: false, vertical: true), fresh,
                .init(width: nil, height: 200), [.unspecified], "vertical fitted")

        measured.removeAll()
        check(root.sizeThatFits(.unspecified) == CGSize(width: 340, height: 200), "root measurement")
        check(measured == [.unspecified], "root received proposed size")
        HostPresentationFixture.invalidate(root)
        measured.removeAll()
        check(root.sizeThatFits(.unspecified) == .zero, "retained root after layout pass")
        check(measured.isEmpty, "expired root did not query stale subview")

        guard failures == 0 else {
            print("PRESENTATION_PUBLIC_API_HOST_FAIL failures=\(failures)/\(assertions)")
            exit(1)
        }
        print("PRESENTATION_PUBLIC_API_HOST_PASS assertions=\(assertions) fitted=unspecified sticky=axis_selective expired_root=safe")
    }
}
