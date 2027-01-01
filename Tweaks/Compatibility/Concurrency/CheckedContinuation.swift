// The nonthrowing Swift 6 API can use iOS 16's checked continuation
// while the compiler handles the executor hop for the isolated parameter.
@_silgen_name("$ss23withCheckedContinuation9isolation8function_xScA_pSgYi_SSyScCyxs5NeverOGXEtYalF")
public func omniCheckedContinuation<Value>(
    isolation: isolated (any Actor)?,
    function: String,
    _ body: (CheckedContinuation<Value, Never>) -> Void
) async -> sending Value {
    await withUnsafeContinuation(isolation: isolation) { continuation in
        body(CheckedContinuation(continuation: continuation, function: function))
    }
}
