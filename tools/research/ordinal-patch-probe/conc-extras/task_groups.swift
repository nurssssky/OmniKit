import _Concurrency

/// Swift 5.8 forwarding shims for Swift 5.9+ / 6.0 task group functions
/// that take an `isolation: (any Actor)? = #isolation` parameter.
///
/// `_$ss13withTaskGroup2of9returning9isolation4bodyq_xm_q_mScA_pSgYiq_ScGyxGzYaXEtYas8SendableRzr0_lF`
@_silgen_name("$ss13withTaskGroup2of9returning9isolation4bodyq_xm_q_mScA_pSgYiq_ScGyxGzYaXEtYas8SendableRzr0_lF")
public func _ok_withTaskGroup<ChildTaskResult, GroupResult>(
    of childTaskResultType: ChildTaskResult.Type,
    returning returnType: GroupResult.Type,
    isolation: (any Actor)?,
    body: (inout TaskGroup<ChildTaskResult>) async -> GroupResult
) async -> GroupResult where ChildTaskResult: Sendable {
    return await withTaskGroup(of: childTaskResultType, returning: returnType, body: body)
}

/// `_$ss21withThrowingTaskGroup2of9returning9isolation4bodyq_xm_q_mScA_pSgYiq_Scgyxs5Error_pGzYaKXEtYaKs8SendableRzr0_lF`
@_silgen_name("$ss21withThrowingTaskGroup2of9returning9isolation4bodyq_xm_q_mScA_pSgYiq_Scgyxs5Error_pGzYaKXEtYaKs8SendableRzr0_lF")
public func _ok_withThrowingTaskGroup<ChildTaskResult, GroupResult>(
    of childTaskResultType: ChildTaskResult.Type,
    returning returnType: GroupResult.Type,
    isolation: (any Actor)?,
    body: (inout ThrowingTaskGroup<ChildTaskResult, Error>) async throws -> GroupResult
) async throws -> GroupResult where ChildTaskResult: Sendable {
    return try await withThrowingTaskGroup(of: childTaskResultType, returning: returnType, body: body)
}

/// `_$ss23withDiscardingTaskGroup9returning9isolation4bodyxxm_ScA_pSgYixs0bcD0VzYaXEtYalF`
/// Note: On iOS 16 (Swift 5.8), `DiscardingTaskGroup` has the same single-word
/// runtime handle layout as `TaskGroup<Void>`.
@_silgen_name("$ss23withDiscardingTaskGroup9returning9isolation4bodyxxm_ScA_pSgYixs0bcD0VzYaXEtYalF")
public func _ok_withDiscardingTaskGroup<GroupResult>(
    returning returnType: GroupResult.Type,
    isolation: (any Actor)?,
    body: (inout TaskGroup<Void>) async -> GroupResult
) async -> GroupResult {
    return await withTaskGroup(of: Void.self, returning: returnType) { group in
        let result = await body(&group)
        await group.waitForAll()
        return result
    }
}

/// `_$ss31withThrowingDiscardingTaskGroup9returning9isolation4bodyxxm_ScA_pSgYixs0bcdE0Vys5Error_pGzYaKXEtYaKlF`
@_silgen_name("$ss31withThrowingDiscardingTaskGroup9returning9isolation4bodyxxm_ScA_pSgYixs0bcdE0Vys5Error_pGzYaKXEtYaKlF")
public func _ok_withThrowingDiscardingTaskGroup<GroupResult>(
    returning returnType: GroupResult.Type,
    isolation: (any Actor)?,
    body: (inout ThrowingTaskGroup<Void, Error>) async throws -> GroupResult
) async throws -> GroupResult {
    return try await withThrowingTaskGroup(of: Void.self, returning: returnType) { group in
        let result = try await body(&group)
        try await group.waitForAll()
        return result
    }
}
