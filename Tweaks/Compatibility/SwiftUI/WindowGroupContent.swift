#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

extension WindowGroup {
    // Match the older-OS branches in the SwiftUI window initializers.
    // SwiftUI 16 accepts a nonescaping builder and can evaluate it eagerly.
    public init(id: String?, title: Text?, @ViewBuilder lazyContent: @escaping () -> Content) {
        switch (id, title) {
        case let (.some(id), .some(title)):
            self.init(title, id: id, content: lazyContent)
        case let (.some(id), nil):
            self.init(id: id, content: lazyContent)
        case let (nil, .some(title)):
            self.init(title, content: lazyContent)
        case (nil, nil):
            self.init(content: lazyContent)
        }
    }
}
