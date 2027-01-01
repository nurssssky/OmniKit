extension Task where Failure == any Error {
    @_silgen_name("$sScTss5Error_pRs_rlE16startOnMainActor8priority_ScTyxsAA_pGScPSg_xyYaYbKScMYccntFZ")
    @discardableResult
    public static func startOnMainActor(
        priority: TaskPriority? = nil,
        @_implicitSelfCapture operation: @escaping @MainActor () async throws -> Success
    ) -> Task<Success, any Error> {
        Task(priority: priority) { @MainActor in
            try await operation()
        }
    }
}

extension Task where Failure == Never {
    @_silgen_name("$sScTss5NeverORs_rlE16startOnMainActor8priority_ScTyxABGScPSg_xyYaYbScMYccntFZ")
    @discardableResult
    public static func startOnMainActor(
        priority: TaskPriority? = nil,
        @_implicitSelfCapture operation: @escaping @MainActor () async -> Success
    ) -> Task<Success, Never> {
        Task(priority: priority) { @MainActor in
            await operation()
        }
    }
}
