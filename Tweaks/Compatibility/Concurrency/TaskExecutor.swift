@frozen
public struct OmniUnownedTaskExecutor: Sendable {
    public var identity: UInt
    public var implementation: UInt

    @inlinable
    public init(identity: UInt, implementation: UInt) {
        self.identity = identity
        self.implementation = implementation
    }
}

public protocol OmniTaskExecutor: Executor {
    func enqueueUnownedJob(_ job: UnownedJob)
    func enqueue(_ job: UnsafeMutableRawPointer)
    func enqueueExecutorJob(_ job: UnsafeMutableRawPointer)
    func asUnownedTaskExecutor() -> OmniUnownedTaskExecutor
}

public extension OmniTaskExecutor {
    func asUnownedTaskExecutor() -> OmniUnownedTaskExecutor {
        let pair = unsafeBitCast(self as any OmniTaskExecutor, to: (UInt, UInt).self)
        return OmniUnownedTaskExecutor(identity: pair.0, implementation: pair.1)
    }
}

@_silgen_name("$ss26withTaskExecutorPreference_9isolation9operationxSch_pSg_ScA_pSgYixyYaq_YKXEtYaq_YKs5ErrorR_r0_lF")
public func omniWithTaskExecutorPreference<T, Failure: Error>(
    _ taskExecutor: (any OmniTaskExecutor)?,
    isolation: isolated (any Actor)? = #isolation,
    operation: () async throws(Failure) -> T
) async throws(Failure) -> T {
    try await operation()
}
