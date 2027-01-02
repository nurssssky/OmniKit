@_silgen_name("swift_taskGroup_cancelAll")
private func omniTaskGroupCancelAll(_ group: UnsafeMutableRawPointer)

@_silgen_name("swift_taskGroup_isCancelled")
private func omniTaskGroupIsCancelled(_ group: UnsafeMutableRawPointer) -> Bool

@frozen
public struct OmniDiscardingTaskGroup {
    public var _group: UnsafeMutableRawPointer

    @inlinable
    public init(_group: UnsafeMutableRawPointer) {
        self._group = _group
    }

    @_silgen_name("$ss19DiscardingTaskGroupV9cancelAllyyF")
    public func cancelAll() {
        omniTaskGroupCancelAll(_group)
    }

    public var isCancelled: Bool {
        @_silgen_name("$ss19DiscardingTaskGroupV11isCancelledSbvg")
        get {
            omniTaskGroupIsCancelled(_group)
        }
    }
}

@frozen
public struct OmniThrowingDiscardingTaskGroup<Failure: Error> {
    public var _group: UnsafeMutableRawPointer

    @inlinable
    public init(_group: UnsafeMutableRawPointer) {
        self._group = _group
    }

    @_silgen_name("$ss27ThrowingDiscardingTaskGroupV9cancelAllyyF")
    public func cancelAll() {
        omniTaskGroupCancelAll(_group)
    }

    public var isCancelled: Bool {
        @_silgen_name("$ss27ThrowingDiscardingTaskGroupV11isCancelledSbvg")
        get {
            omniTaskGroupIsCancelled(_group)
        }
    }
}

@_silgen_name("$ss23withDiscardingTaskGroup9returning9isolation4bodyxxm_ScA_pSgYixs0bcD0VzYaXEtYalF")
public func omniWithDiscardingTaskGroup<GroupResult>(
    returning returnType: GroupResult.Type = GroupResult.self,
    isolation: isolated (any Actor)? = #isolation,
    body: (inout OmniDiscardingTaskGroup) async -> GroupResult
) async -> GroupResult {
    await withTaskGroup(of: Void.self, returning: GroupResult.self, isolation: isolation) { group in
        let raw = unsafeBitCast(group, to: UnsafeMutableRawPointer.self)
        var discarding = OmniDiscardingTaskGroup(_group: raw)
        let result = await body(&discarding)
        await group.waitForAll(isolation: isolation)
        return result
    }
}

@_silgen_name("$ss31withThrowingDiscardingTaskGroup9returning9isolation4bodyxxm_ScA_pSgYixs0bcdE0Vys5Error_pGzYaKXEtYaKlF")
public func omniWithThrowingDiscardingTaskGroup<GroupResult>(
    returning returnType: GroupResult.Type = GroupResult.self,
    isolation: isolated (any Actor)? = #isolation,
    body: (inout OmniThrowingDiscardingTaskGroup<any Error>) async throws -> GroupResult
) async throws -> GroupResult {
    try await withThrowingTaskGroup(of: Void.self, returning: GroupResult.self, isolation: isolation) { group in
        let raw = unsafeBitCast(group, to: UnsafeMutableRawPointer.self)
        var discarding = OmniThrowingDiscardingTaskGroup<any Error>(_group: raw)
        do {
            let result = try await body(&discarding)
            // waitForAll delays the first error until all children finish.
            // A discarding group should cancel siblings at the first failure.
            while let _ = try await group.next(isolation: isolation) {}
            return result
        } catch {
            discarding.cancelAll()
            _ = try? await group.waitForAll(isolation: isolation)
            throw error
        }
    }
}
