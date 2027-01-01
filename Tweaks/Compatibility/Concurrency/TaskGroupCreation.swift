// The isolated argument selects the executor before entering the legacy
// API. The system retains ownership of task cleanup and error handling.
@_silgen_name("$ss13withTaskGroup2of9returning9isolation4bodyq_xm_q_mScA_pSgYiq_ScGyxGzYaXEtYas8SendableRzr0_lF")
public func omniWithTaskGroup<Child: Sendable, Result>(
    of child: Child.Type,
    returning result: Result.Type,
    isolation: isolated (any Actor)?,
    body: (inout TaskGroup<Child>) async -> Result
) async -> Result {
    await _unsafeInheritExecutor_withTaskGroup(of: child, returning: result, body: body)
}

@_silgen_name("$ss21withThrowingTaskGroup2of9returning9isolation4bodyq_xm_q_mScA_pSgYiq_Scgyxs5Error_pGzYaKXEtYaKs8SendableRzr0_lF")
public func omniWithThrowingTaskGroup<Child: Sendable, Result>(
    of child: Child.Type,
    returning result: Result.Type,
    isolation: isolated (any Actor)?,
    body: (inout ThrowingTaskGroup<Child, Error>) async throws -> Result
) async rethrows -> Result {
    try await _unsafeInheritExecutor_withThrowingTaskGroup(of: child, returning: result, body: body)
}
