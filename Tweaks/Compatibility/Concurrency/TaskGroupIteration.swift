// Bind next() explicitly. Swift 6 also accepts a parameterless call to
// next(isolation:) via its default argument, which would recurse here.
extension TaskGroup {
    @_silgen_name("$sScG4nextxSgyYaF")
    private mutating func legacyNext() async -> ChildTaskResult?

    @_silgen_name("$sScG4next9isolationxSgScA_pSgYi_tYaF")
    public mutating func omniNext(isolation: isolated (any Actor)?) async -> ChildTaskResult? {
        await legacyNext()
    }

    @_silgen_name("$sScG22awaitAllRemainingTasks9isolationyScA_pSgYi_tYaF")
    public mutating func omniAwaitAll(isolation: isolated (any Actor)?) async {
        while let _ = await legacyNext() {}
    }
}

extension ThrowingTaskGroup {
    @_silgen_name("$sScg4nextxSgyYaKF")
    private mutating func legacyNext() async throws -> ChildTaskResult?

    @_silgen_name("$sScg4next9isolationxSgScA_pSgYi_tYaKF")
    public mutating func omniNext(isolation: isolated (any Actor)?) async throws -> ChildTaskResult? {
        try await legacyNext()
    }
}

extension TaskGroup.Iterator {
    @_silgen_name("$sScG8IteratorV4next9isolationxSgScA_pSgYi_tYaF")
    public mutating func omniNext(isolation: isolated (any Actor)?) async -> Element? {
        await next()
    }
}

extension ThrowingTaskGroup.Iterator {
    @_silgen_name("$sScg8IteratorV4next9isolationxSgScA_pSgYi_tYaq_YKF")
    public mutating func omniNext(isolation: isolated (any Actor)?) async throws(Failure) -> Element? {
        do {
            return try await next()
        } catch {
            throw error as! Failure
        }
    }
}
