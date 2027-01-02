import Foundation
import ShaderValueProvider

@main
struct ShaderArgumentHostClient {
    static func main() {
        typealias Argument = Shader.Argument
        var checks = 0
        func check(_ actual: Argument, _ expected: Argument, _ label: String) {
            precondition(actual == expected, label)
            checks += 1
        }
        // Verify the exact BinaryFloatingPoint generic API in independent
        // source, not a Float-only overload selected by literals.
        func verify<T: BinaryFloatingPoint>(_ values: [T]) {
            for x in values { check(.float(x), ._float(Float(x)), "scalar conversion") }
            for i in values.indices {
                let x = values[i]
                let y = values[(i + 1) % values.count]
                let z = values[(i + 2) % values.count]
                let w = values[(i + 3) % values.count]
                check(.float2(x, y), ._float2(Float(x), Float(y)), "two components")
                check(.float3(x, y, z), ._float3(Float(x), Float(y), Float(z)), "three components")
                check(.float4(x, y, z, w), ._float4(Float(x), Float(y), Float(z), Float(w)), "four components")
            }
        }
        verify([Float.zero, -1.5, 3.25, Float.leastNonzeroMagnitude, Float.greatestFiniteMagnitude])
        verify([Double.zero, -1.5, 3.25, Double.leastNonzeroMagnitude, Double.greatestFiniteMagnitude])
        verify([CGFloat.zero, -2.25, 4.5, CGFloat.leastNonzeroMagnitude, CGFloat.greatestFiniteMagnitude])
        for (x, y): (CGFloat, CGFloat) in [(0, 0), (3, 7), (-5.25, 19.5),
                                                 (.greatestFiniteMagnitude, -.greatestFiniteMagnitude)] {
            check(.float2(CGPoint(x: x, y: y)), ._float2(Float(x), Float(y)), "point components")
        }
        check(.float(2), ._float(2), "literal scalar")
        check(.float2(3, 7), ._float2(3, 7), "literal two")
        check(.float3(5, 6, 7), ._float3(5, 6, 7), "literal three")
        check(.float4(1, 2, 3, 4), ._float4(1, 2, 3, 4), "literal four")

        // Construct a data-backed library value without loading it. The
        // existing dynamic callable function receives the numeric values.
        let library = ShaderLibrary(data: Data([1, 2, 3]))
        let shader = library.sample(.float(2), .float2(CGPoint(x: 3, y: 7)),
                                    .float3(5, 6, 7), .float4(1, 2, 3, 4))
        precondition(shader == Shader(function: library.sample,
            arguments: [._float(2), ._float2(3, 7), ._float3(5, 6, 7), ._float4(1, 2, 3, 4)]))
        checks += 1
        print("SHADER_ARGUMENT_SOURCE_CLIENT_PASS cases=\(checks)")
    }
}
