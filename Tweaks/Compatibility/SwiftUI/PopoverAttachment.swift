import SwiftUI

// SwiftUI 18 introduced overloads without an explicit arrow edge. Use
// the legacy default chosen by the SDK's own pre-18 availability branch.
public extension View {
    func popover<Content: View>(
        isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        popover(isPresented: isPresented, attachmentAnchor: attachmentAnchor, arrowEdge: .top, content: content)
    }

    func popover<Item: Identifiable, Content: View>(
        item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        popover(item: item, attachmentAnchor: attachmentAnchor, arrowEdge: .top, content: content)
    }
}

private func firstArrowEdge(_ edges: Edge.Set?) -> Edge {
    guard let edges else { return .top }
    if edges.contains(.top) { return .top }
    if edges.contains(.bottom) { return .bottom }
    if edges.contains(.leading) { return .leading }
    if edges.contains(.trailing) { return .trailing }
    return .top
}

// The 18.1 branch in the inlined SDK wrapper also imports these bodies and
// their opaque descriptors. Legacy popovers support a single edge.
public extension View {
    func popoverCore<Content: View>(
        isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor,
        arrowEdges: Edge.Set?, isDetachable: Bool, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        popover(isPresented: isPresented, attachmentAnchor: attachmentAnchor,
                arrowEdge: firstArrowEdge(arrowEdges), content: content)
    }

    func popoverCore<Item: Identifiable, Content: View>(
        item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor,
        arrowEdges: Edge.Set?, @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        popover(item: item, attachmentAnchor: attachmentAnchor,
                arrowEdge: firstArrowEdge(arrowEdges), content: content)
    }
}
