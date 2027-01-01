import SwiftUI

public protocol PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize
}

// LayoutSubview is only valid for a single layout pass. A retained root must
// not keep an old SwiftUI graph alive or call it after that pass has ended.
final class PresentationMeasurement {
    var subview: LayoutSubview?
    init(_ subview: LayoutSubview) { self.subview = subview }
}

public struct PresentationSizingRoot {
    let measurement: PresentationMeasurement

    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        measurement.subview?.sizeThatFits(proposal) ?? .zero
    }
}

public struct PresentationSizingContext {
    let available: ProposedViewSize
    let previous: CGSize?
}

public struct AutomaticPresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        context.available
    }
}

public struct FittedPresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(root.sizeThatFits(.unspecified))
    }
}

public struct FormPresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        // Classic iPad form sheet ideal size, bounded by the current host.
        ProposedViewSize(width: min(540, context.available.width ?? 540),
                         height: min(620, context.available.height ?? 620))
    }
}

public struct PagePresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        // Let the host determine the page height and preserve its compact width.
        ProposedViewSize(width: min(768, context.available.width ?? 768), height: context.available.height)
    }
}

public extension PresentationSizing where Self == AutomaticPresentationSizing {
    static var automatic: AutomaticPresentationSizing { .init() }
}

public extension PresentationSizing where Self == FittedPresentationSizing {
    static var fitted: FittedPresentationSizing { .init() }
}

public extension PresentationSizing where Self == FormPresentationSizing {
    static var form: FormPresentationSizing { .init() }
}

public extension PresentationSizing where Self == PagePresentationSizing {
    static var page: PagePresentationSizing { .init() }
}

private struct AdjustedSizing<Base: PresentationSizing>: PresentationSizing {
    let base: Base
    let horizontal: Bool
    let vertical: Bool
    let sticky: Bool

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        var proposal = base.proposedSize(for: root, context: context)
        if sticky {
            if let previous = context.previous {
                if horizontal { proposal.width = max(previous.width, proposal.width ?? 0) }
                if vertical { proposal.height = max(previous.height, proposal.height ?? 0) }
            }
        } else {
            let ideal = root.sizeThatFits(ProposedViewSize(width: horizontal ? nil : proposal.width,
                                                          height: vertical ? nil : proposal.height))
            if horizontal { proposal.width = ideal.width }
            if vertical { proposal.height = ideal.height }
        }
        return proposal
    }
}

public extension PresentationSizing {
    func fitted(horizontal: Bool, vertical: Bool) -> some PresentationSizing {
        AdjustedSizing(base: self, horizontal: horizontal, vertical: vertical, sticky: false)
    }

    func sticky(horizontal: Bool = false, vertical: Bool = false) -> some PresentationSizing {
        AdjustedSizing(base: self, horizontal: horizontal, vertical: vertical, sticky: true)
    }
}
