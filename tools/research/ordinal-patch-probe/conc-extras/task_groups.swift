import _Concurrency

// The two ordinary task group adapters now live in
// Tweaks/Compatibility/Concurrency/TaskGroupCreation.swift.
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
