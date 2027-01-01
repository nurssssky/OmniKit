import SwiftUI

@_silgen_name("omnikit_textBaseline")
public func textBaseline(last: Bool) -> VerticalAlignment {
    last ? .lastTextBaseline : .firstTextBaseline
}
