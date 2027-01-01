import SwiftUI
import UIKit

extension SwiftUIClient {
    @MainActor
    static func verifyShaders() {
        let data = Data([13, 29, 47, 83])
        let library = ShaderLibrary(data: data)
        let file = URL(fileURLWithPath: "absent.metallib", relativeTo: Bundle.main.bundleURL)
        let fromFile = ShaderLibrary(url: file)
        let fromApp = ShaderLibrary.bundle(.main)
        precondition(fromApp == .default && library != fromApp && library != fromFile)
        precondition(ShaderLibrary.sample == fromApp.sample)
        precondition(fromFile.sample == ShaderFunction(library: fromFile, name: "sample"))
        precondition(library.sample != fromFile.sample && library.sample != library.different)
        let values: [Shader.Argument] = [
            .float(2), .float2(CGPoint(x: 3, y: 7)), .float3(5, 6, 7), .float4(1, 2, 3, 4),
            .floatArray([2, 5]), .boundingRect, .color(.red), .colorArray([.blue, .green]),
            .image(Image(systemName: "circle")), .data(data),
        ]
        let shader = library.sample(.float(2), .float2(3, 7), .float3(5, 6, 7), .float4(1, 2, 3, 4),
                                    .floatArray([2, 5]), .boundingRect, .color(.red), .colorArray([.blue, .green]),
                                    .image(Image(systemName: "circle")), .data(data))
        precondition(shader == Shader(function: library.sample, arguments: values))
        precondition(shader.arguments == values && shader.function.library == library)
        var copy = shader
        copy.function.name = "renamed"
        copy.function.library = fromApp
        copy.dithersColor.toggle()
        copy.arguments[5] = .float(1)
        precondition(copy != shader && shader.function.name == "sample" && shader.arguments[5] == .boundingRect)
        precondition(copy.function == fromApp.renamed && copy.dithersColor != shader.dithersColor)
        precondition(copy.arguments[3] != .float4(1, 2, 3, 5))
        precondition(copy.arguments[7] != .colorArray([.green, .blue]))
        precondition(copy.arguments[9] != .data(Data([13, 29])))
        let uses: Set<Shader.UsageType> = [.colorEffect, .layerEffect, .distortionEffect, .shapeStyle]
        precondition(uses.count == 4)
        var failures = 0
        Task { @MainActor in
            for source in [fromFile, ShaderLibrary(data: Data()), fromApp] {
                do {
                    try await source.omnikitMissing().compile(as: .colorEffect)
                    preconditionFailure("An absent Metal library compiled successfully")
                } catch {
                    failures += 1
                }
            }
        }
        runFrames(for: 4) { failures == 3 }
        precondition(failures == 3)
        func render<V: View>(_ view: V) -> Data {
            ImageRenderer(content: view.frame(width: 32, height: 24)).uiImage!.pngData()!
        }
        let base = Color.red
        precondition(render(base) == render(base.colorEffect(shader)))
        let expected = render(base.visualEffect { effect, _ in effect.opacity(0.5).offset(x: 3) })
        let actual = render(base.visualEffect { effect, _ in effect.opacity(0.5).colorEffect(shader).offset(x: 3) })
        precondition(actual == expected && expected != render(base))
        print("SWIFTUI_SHADER_PASS arguments=10 libraries=3 copy=independent usages=4 rejected=3 chain=preserved")
    }
}
