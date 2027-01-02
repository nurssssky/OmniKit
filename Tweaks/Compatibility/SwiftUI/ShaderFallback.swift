import Foundation
import SwiftUI

public struct Shader: Equatable, Sendable {
    public struct Argument: Equatable, Sendable {
        // Image and Color predate their SDK Sendable annotations on iOS 16.
        // Store the values without rendering either off the main actor.
        private enum Storage: Equatable, @unchecked Sendable {
            case float(Float)
            case float2(SIMD2<Float>)
            case float3(SIMD3<Float>)
            case float4(SIMD4<Float>)
            case floatArray([Float])
            case boundingRect
            case color(Color)
            case colorArray([Color])
            case image(Image)
            case data(Data)
        }

        private let storage: Storage

        public static func _float(_ x: Float) -> Argument { Argument(storage: .float(x)) }
        public static func _float2(_ x: Float, _ y: Float) -> Argument {
            Argument(storage: .float2(SIMD2(x, y)))
        }
        public static func _float3(_ x: Float, _ y: Float, _ z: Float) -> Argument {
            Argument(storage: .float3(SIMD3(x, y, z)))
        }
        public static func _float4(_ x: Float, _ y: Float, _ z: Float, _ w: Float) -> Argument {
            Argument(storage: .float4(SIMD4(x, y, z, w)))
        }
        // The SDK exposes these conversions as client-emitted conveniences.
        // Delegate to the existing Float factories so no new provider
        // exports or argument storage representations are required.
        @_alwaysEmitIntoClient
        public static func float<T: BinaryFloatingPoint>(_ x: T) -> Argument {
            _float(Float(x))
        }

        @_alwaysEmitIntoClient
        public static func float2<T: BinaryFloatingPoint>(_ x: T, _ y: T) -> Argument {
            _float2(Float(x), Float(y))
        }

        @_alwaysEmitIntoClient
        public static func float2(_ point: CGPoint) -> Argument {
            _float2(Float(point.x), Float(point.y))
        }

        @_alwaysEmitIntoClient
        public static func float3<T: BinaryFloatingPoint>(_ x: T, _ y: T, _ z: T) -> Argument {
            _float3(Float(x), Float(y), Float(z))
        }

        @_alwaysEmitIntoClient
        public static func float4<T: BinaryFloatingPoint>(_ x: T, _ y: T, _ z: T, _ w: T) -> Argument {
            _float4(Float(x), Float(y), Float(z), Float(w))
        }

        public static func floatArray(_ array: [Float]) -> Argument { Argument(storage: .floatArray(array)) }
        public static var boundingRect: Argument { Argument(storage: .boundingRect) }
        public static func color(_ color: Color) -> Argument { Argument(storage: .color(color)) }
        public static func colorArray(_ array: [Color]) -> Argument { Argument(storage: .colorArray(array)) }
        public static func image(_ image: Image) -> Argument { Argument(storage: .image(image)) }
        public static func data(_ data: Data) -> Argument { Argument(storage: .data(data)) }
    }

    public var function: ShaderFunction
    public var arguments: [Argument]
    public var dithersColor = false

    public init(function: ShaderFunction, arguments: [Argument]) {
        self.function = function
        self.arguments = arguments
    }
}

@dynamicCallable
public struct ShaderFunction: Equatable, Sendable {
    public var library: ShaderLibrary
    public var name: String

    public init(library: ShaderLibrary, name: String) {
        self.library = library
        self.name = name
    }

    public func dynamicallyCall(withArguments args: [Shader.Argument]) -> Shader {
        Shader(function: self, arguments: args)
    }
}

// SwiftUI 16 cannot attach a stitchable function to a render pass. Preserve
// the underlying content and the rest of the visual effect chain.
public extension View {
    func colorEffect(_ shader: Shader, isEnabled: Bool = true) -> some View { self }
}

public extension VisualEffect {
    func colorEffect(_ shader: Shader, isEnabled: Bool = true) -> some VisualEffect { self }
}
