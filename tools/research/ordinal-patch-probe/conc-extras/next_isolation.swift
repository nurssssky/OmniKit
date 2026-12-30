import _Concurrency

/// Swift 5.8 shim for Swift 6's `AsyncIteratorProtocol.next(isolation:)`.
///
/// On iOS 16.7.16 (Swift 5.8), `AsyncIteratorProtocol` has no `Failure`
/// associated type and no `next(isolation:)` requirement. When newer apps
/// call the `Tj` dispatch thunk (`_$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTj`),
/// forwarding directly through this Swift 5.8 generic helper dispatches to the
/// real iOS 16 `AsyncIteratorProtocol.next()` requirement using the runtime's
/// own witness table and async context conventions.
@_silgen_name("omnikit_scI_next_isolation_forward")
public func _omnikitScINextIsolationForward<I: AsyncIteratorProtocol>(
    _ iterator: inout I
) async throws -> I.Element? {
    return try await iterator.next()
}
