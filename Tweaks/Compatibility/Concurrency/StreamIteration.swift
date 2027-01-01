// Compile the isolated entry points with Swift 6 so its async calling
// convention is preserved. The underlying iterator is the iOS 16 value.
extension AsyncStream.Iterator {
    @_silgen_name("$sScS8IteratorV4next9isolationxSgScA_pSgYi_tYaF")
    public mutating func omniNext(isolation actor: isolated (any Actor)?) async -> Element? {
        await next()
    }
}

extension AsyncThrowingStream.Iterator {
    @_silgen_name("$sScs8IteratorV4next9isolationxSgScA_pSgYi_tYaq_YKF")
    public mutating func omniNext(isolation actor: isolated (any Actor)?) async throws(Failure) -> Element? {
        do {
            return try await next()
        } catch {
            // Legacy throwing streams are constructed with Failure == Error.
            // Keep the generic typed-throws ABI at the caller boundary.
            throw error as! Failure
        }
    }
}
