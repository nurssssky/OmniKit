import SwiftUI

public protocol TextEditorStyle {
    associatedtype Body: View
    typealias Configuration = TextEditorStyleConfiguration
    @MainActor @ViewBuilder func makeBody(configuration: Configuration) -> Body
}

public struct TextEditorStyleConfiguration {
    fileprivate let editor: AnyView
}

public struct PlainTextEditorStyle: TextEditorStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.editor.scrollContentBackground(.hidden)
    }
}

public struct AutomaticTextEditorStyle: TextEditorStyle {
    public init() {}

    public struct Body: View {
        fileprivate let editor: AnyView
        public var body: some View { editor }
    }

    public func makeBody(configuration: Configuration) -> Body {
        Body(editor: configuration.editor)
    }
}

private struct StyledEditor<Style: TextEditorStyle>: ViewModifier {
    let style: Style

    func body(content: Content) -> some View {
        style.makeBody(configuration: .init(editor: AnyView(content)))
    }
}

public extension View {
    func textEditorStyle<S: TextEditorStyle>(_ style: S) -> some View {
        modifier(StyledEditor(style: style))
    }
}
