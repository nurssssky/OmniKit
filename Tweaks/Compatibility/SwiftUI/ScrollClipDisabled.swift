import SwiftUI

public extension View {
    func scrollClipDisabled(_ disabled: Bool = true) -> some View {
        background(ScrollAttachment(initial: Optional<Bool>.none, restore: { scroll, original in
            if let original { scroll.clipsToBounds = original }
        }) { scroll, _, original in
            if original == nil { original = scroll.clipsToBounds }
            scroll.clipsToBounds = disabled ? false : (original ?? true)
        })
    }
}
