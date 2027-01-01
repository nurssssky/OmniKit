import Dispatch
import Foundation
import Metal
import SwiftUI

@dynamicMemberLookup
public struct ShaderLibrary: Equatable, @unchecked Sendable {
    private enum Source: Equatable {
        case bundle(Bundle)
        case data(Data)
        case url(URL)
    }

    private let source: Source

    private init(source: Source) { self.source = source }
    public static let `default` = bundle(.main)
    public static func bundle(_ bundle: Bundle) -> ShaderLibrary { ShaderLibrary(source: .bundle(bundle)) }
    public init(data: Data) { source = .data(data) }
    public init(url: URL) { source = .url(url) }

    public static subscript(dynamicMember name: String) -> ShaderFunction {
        Self.default[dynamicMember: name]
    }

    public subscript(dynamicMember name: String) -> ShaderFunction {
        ShaderFunction(library: self, name: name)
    }

    fileprivate func load(on device: MTLDevice) throws -> MTLLibrary {
        switch source {
        case .bundle(let bundle):
            return try device.makeDefaultLibrary(bundle: bundle)
        case .data(let data):
            guard !data.isEmpty else { throw ShaderError.emptyLibrary }
            let bytes = data.withUnsafeBytes { DispatchData(bytes: $0) }
            return try device.makeLibrary(data: bytes)
        case .url(let url):
            guard url.isFileURL else { throw URLError(.unsupportedURL) }
            return try device.makeLibrary(URL: url)
        }
    }
}

private enum ShaderError: Error {
    case unavailableDevice
    case emptyLibrary
    case missingFunction(String)
    case notStitchable(String)
}

public extension Shader {
    struct UsageType: Hashable, Sendable {
        private let kind: UInt8
        public static let shapeStyle = Self(kind: 0)
        public static let colorEffect = Self(kind: 1)
        public static let distortionEffect = Self(kind: 2)
        public static let layerEffect = Self(kind: 3)
    }

    // All four usage types require a visible Metal function. This checks
    // the actual library and entry point. The iOS 17 SwiftUI render pipeline
    // that would check the full signature is unavailable here.
    func compile(as type: UsageType) async throws {
        try Task.checkCancellation()
        guard let device = MTLCreateSystemDefaultDevice() else { throw ShaderError.unavailableDevice }
        let library = try function.library.load(on: device)
        try Task.checkCancellation()
        guard let entry = library.makeFunction(name: function.name) else {
            throw ShaderError.missingFunction(function.name)
        }
        guard entry.functionType == .visible else { throw ShaderError.notStitchable(function.name) }
    }
}
