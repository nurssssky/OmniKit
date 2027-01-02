import Foundation
import TextRendererHost

// An SDK-style conformer only needs to implement draw. The two other
// requirements must have defaults in the provider's source interface.
struct DrawOnly: TextRenderer {
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {}
}

struct Custom: TextRenderer {
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {}
    var displayPadding: EdgeInsets { .init(top: 1, leading: 2, bottom: 3, trailing: 4) }
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        .init(width: 37, height: 41)
    }
}

@main
struct TextRendererDefaultsHostTests {
    static func main() {
        let proposals = [
            ProposedViewSize(width: nil, height: nil),
            ProposedViewSize(width: 0, height: 0),
            ProposedViewSize(width: 70, height: nil),
            ProposedViewSize(width: nil, height: 21),
            ProposedViewSize(width: .infinity, height: 20),
        ]
        let fallback = CGSize(width: 7, height: 12)
        var seen: [ProposedViewSize] = []
        let proxy = TextProxy.hostProxy(fallback: fallback) { proposal in
            seen.append(proposal)
            return CGSize(width: proposal.width ?? 19, height: proposal.height ?? 23)
        }
        let defaultRenderer = DrawOnly()
        let zero = EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)
        func generic<R: TextRenderer>(_ renderer: R, _ proposal: ProposedViewSize) -> (EdgeInsets, CGSize) {
            (renderer.displayPadding, renderer.sizeThatFits(proposal: proposal, text: proxy))
        }
        func existential(_ renderer: any TextRenderer, _ proposal: ProposedViewSize) -> (EdgeInsets, CGSize) {
            (renderer.displayPadding, renderer.sizeThatFits(proposal: proposal, text: proxy))
        }
        for proposal in proposals {
            let expected = CGSize(width: proposal.width ?? 19, height: proposal.height ?? 23)
            let direct = defaultRenderer.sizeThatFits(proposal: proposal, text: proxy)
            precondition(defaultRenderer.displayPadding == zero && direct == expected)
            let g = generic(defaultRenderer, proposal)
            precondition(g.0 == zero && g.1 == expected)
            let e = existential(defaultRenderer, proposal)
            precondition(e.0 == zero && e.1 == expected)
        }
        precondition(seen == proposals.flatMap { [$0, $0, $0] }, "default sizing forwards exact proposal")
        let custom = Custom()
        let g = generic(custom, proposals[0])
        let e = existential(custom, proposals[0])
        precondition(g.0 == custom.displayPadding && e.0 == custom.displayPadding)
        precondition(g.1 == CGSize(width: 37, height: 41) && e.1 == g.1)
        precondition(seen.count == 15, "custom override doesn't call default measurement")

        // Existing lifetime guard: a retained proxy cannot access an expired
        // native layout subview. The default uses exactly the proxy's fallback.
        proxy.hostExpire()
        precondition(defaultRenderer.sizeThatFits(proposal: proposals[0], text: proxy) == fallback)
        precondition(seen.count == 15)
        print("TEXT_RENDERER_DEFAULTS_HOST_PASS proposals=5 direct=pass generic=pass existential=pass override=preserved expiredProxy=fallback")
    }
}
