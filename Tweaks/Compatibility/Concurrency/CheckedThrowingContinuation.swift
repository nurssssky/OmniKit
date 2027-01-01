// Preserve error delivery and the system double-resume checks.
@_silgen_name("$ss31withCheckedThrowingContinuation9isolation8function_xScA_pSgYi_SSyScCyxs5Error_pGXEtYaKlF")
public func omniCheckedThrowingContinuation<Value>(
    isolation: isolated (any Actor)?,
    function: String,
    _ body: (CheckedContinuation<Value, Error>) -> Void
) async throws -> sending Value {
    try await withUnsafeThrowingContinuation(isolation: isolation) { continuation in
        body(CheckedContinuation(continuation: continuation, function: function))
    }
}
