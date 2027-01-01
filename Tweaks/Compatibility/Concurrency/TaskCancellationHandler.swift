// Use the system registration so cancellation before registration and
// cancellation during the operation both follow the task runtime.
@_silgen_name("$ss27withTaskCancellationHandler9operation8onCancel9isolationxxyYaKXE_yyYbXEScA_pSgYitYaKlF")
public func omniWithCancellationHandler<Value>(
    operation: () async throws -> Value,
    onCancel handler: @Sendable () -> Void,
    isolation: isolated (any Actor)?
) async rethrows -> Value {
    try await _unsafeInheritExecutor_withTaskCancellationHandler(operation: operation, onCancel: handler)
}
