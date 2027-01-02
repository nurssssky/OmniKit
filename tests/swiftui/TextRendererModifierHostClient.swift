import Foundation
import TextModifierProvider

private struct Content: View, Equatable { let name: String }
private struct ProbeRenderer: TextRenderer, Equatable {
    let token: Int
    let label: String
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        preconditionFailure("The value-forwarding fixture must never draw")
    }
}

@main
struct TextRendererModifierHostClient {
    static func main() {
        var count = 0
        func verify<V: View, R: TextRenderer & Equatable>(
            _ content: V, renderer: R, checkContent: (V) -> Bool
        ) {
            let result = content.textRenderer(renderer)
            guard let wrapper = result as? ModifiedContent<V, _TextRendererViewModifier<R>> else {
                preconditionFailure("The source convenience did not use the owned text renderer modifier")
            }
            precondition(checkContent(wrapper.content))
            precondition(wrapper.modifier.hostStoredRenderer == renderer)
            count += 2
        }
        let content = Content(name: "original")
        for i in [-2, 0, 7] {
            verify(content, renderer: ProbeRenderer(token: i, label: "renderer")) { $0 == content }
        }
        // Verify chaining preserves the original wrapped value and each
        // independent renderer value, without running a graph or rendering.
        let first = ProbeRenderer(token: 1, label: "first")
        let second = ProbeRenderer(token: 2, label: "second")
        let firstView = content.textRenderer(first)
        verify(firstView, renderer: second) { value in
            guard let wrapper = value as? ModifiedContent<Content, _TextRendererViewModifier<ProbeRenderer>> else {
                return false
            }
            return wrapper.content == content && wrapper.modifier.hostStoredRenderer == first
        }
        print("TEXT_RENDERER_MODIFIER_SOURCE_CLIENT_PASS cases=\(count)")
    }
}
