import CoreText
import Foundation
import UIKit
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public extension GraphicsContext {
    func draw(_ line: Text.Layout.Line, options: Text.Layout.DrawingOptions = []) {
        for run in line { draw(run, options: options) }
    }

    func draw(_ run: Text.Layout.Run, options: Text.Layout.DrawingOptions = []) {
        draw(run[run.indices], options: options)
    }

    func draw(_ slice: Text.Layout.RunSlice, options: Text.Layout.DrawingOptions = []) {
        let range = slice.glyphRange
        guard range.length > 0 else { return }
        let run = slice.run
        let attributes = CTRunGetAttributes(run.glyphs) as NSDictionary
        withCGContext { context in
            context.saveGState()
            defer { context.restoreGState() }
            context.translateBy(x: run.origin.x, y: run.origin.y)
            context.scaleBy(x: 1, y: -1)
            context.textMatrix = .identity
            context.textPosition = .zero
            if options.rawValue & 1 != 0 { context.setShouldSubpixelQuantizeFonts(false) }
            if let color = attributes[NSAttributedString.Key.foregroundColor.rawValue] as? UIColor {
                context.setFillColor(color.cgColor)
            }
            CTRunDraw(run.glyphs, context, range)
        }
    }
}
