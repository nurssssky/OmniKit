import Foundation

// Host shapes only: the production code computes every sizing proposal.
public struct ProposedViewSize: Equatable {
    public var width: CGFloat?
    public var height: CGFloat?
    public static let unspecified = Self(width: nil, height: nil)
    public init(width: CGFloat?, height: CGFloat?) { self.width = width; self.height = height }
    public init(_ size: CGSize) { width = size.width; height = size.height }
}

public struct LayoutSubview {
    let measure: (ProposedViewSize) -> CGSize
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { measure(proposal) }
}

private struct FixedProposal: PresentationSizing {
    let proposal: ProposedViewSize
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        proposal
    }
}

@main
struct PresentationProposalHostTests {
    static func main() {
        var assertions = 0, failures = 0
        func check(_ condition: Bool, _ label: String) {
            assertions += 1
            if !condition { failures += 1; print("PRESENTATION_PROPOSAL_DEFECT: \(label)") }
        }
        var measured: [ProposedViewSize] = []
        let subview = LayoutSubview { proposal in
            measured.append(proposal)
            // Content whose ideal height changes when width is constrained.
            return CGSize(width: proposal.width ?? 340, height: proposal.height ?? (proposal.width == 420 ? 260 : 200))
        }
        let root = PresentationSizingRoot(measurement: PresentationMeasurement(subview))
        for offered in [ProposedViewSize(width: 1000, height: 900), .init(width: 120, height: 80),
                        .init(width: nil, height: 800), .unspecified] {
            let context = PresentationSizingContext(available: offered, previous: nil)
            let automatic = AutomaticPresentationSizing().proposedSize(for: root, context: context)
            let form = FormPresentationSizing().proposedSize(for: root, context: context)
            check(automatic == form, "iOS automatic should match form for \(offered)")
        }
        check(measured.isEmpty, "automatic/form measured the content")

        let available = ProposedViewSize(width: 1000, height: 900)
        func sticky(_ base: ProposedViewSize, _ previous: CGSize?, _ horizontal: Bool, _ vertical: Bool,
                    _ expected: ProposedViewSize, _ expectedMeasurements: [ProposedViewSize], _ label: String) {
            measured.removeAll()
            let context = PresentationSizingContext(available: available, previous: previous)
            let result = FixedProposal(proposal: base).sticky(horizontal: horizontal, vertical: vertical)
                .proposedSize(for: root, context: context)
            check(result == expected, "\(label): got \(result), expected \(expected)")
            check(measured == expectedMeasurements, "\(label): measured \(measured), expected \(expectedMeasurements)")
        }

        let small = CGSize(width: 160, height: 100)
        let large = CGSize(width: 500, height: 450)
        let horizontal = ProposedViewSize(width: nil, height: 80)
        let vertical = ProposedViewSize(width: 420, height: nil)
        let both = ProposedViewSize.unspecified
        sticky(vertical, small, false, true, .init(width: 420, height: 260), [vertical], "vertical growth")
        sticky(vertical, large, false, true, .init(width: 420, height: 450), [vertical], "vertical no shrink")
        sticky(horizontal, small, true, false, .init(width: 340, height: 80), [horizontal], "horizontal growth")
        sticky(horizontal, large, true, false, .init(width: 500, height: 80), [horizontal], "horizontal no shrink")
        sticky(both, small, true, true, .init(width: 340, height: 200), [both], "both grow, one measurement")
        sticky(both, large, true, true, .init(large), [both], "both stay, one measurement")
        sticky(both, nil, true, true, both, [], "first layout defers unspecified axes")
        sticky(both, small, false, false, both, [], "no sticky axes")
        sticky(both, small, true, false, .init(width: 340, height: nil), [both], "nonsticky axis stays nil")
        let fixed = ProposedViewSize(width: 200, height: 180)
        sticky(fixed, small, true, true, fixed, [], "explicit growth")
        sticky(fixed, large, true, true, .init(large), [], "explicit no shrink")
        sticky(vertical, large, true, false, .init(width: 500, height: nil), [], "nil only on inactive axis")

        guard failures == 0 else {
            print("PRESENTATION_PROPOSAL_HOST_FAIL failures=\(failures)/\(assertions)")
            exit(1)
        }
        print("PRESENTATION_PROPOSAL_HOST_PASS assertions=\(assertions) automatic=form sticky=grows+holds nonsticky=unchanged measurements=bounded")
    }
}
