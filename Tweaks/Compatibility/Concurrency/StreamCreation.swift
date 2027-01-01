// The legacy initializer calls the builder synchronously, including for
// zero-capacity buffers. Keep the requested policy on the stream itself.
extension AsyncStream {
    @_silgen_name("$sScS10makeStream2of15bufferingPolicyScSyxG6stream_ScS12ContinuationVyx_G12continuationtxm_AG09BufferingE0Oyx__GtFZ")
    public static func omniStream(
        of type: Element.Type,
        bufferingPolicy policy: Continuation.BufferingPolicy
    ) -> (stream: AsyncStream, continuation: Continuation) {
        var handle: Continuation!
        let stream = AsyncStream(type, bufferingPolicy: policy) { handle = $0 }
        return (stream, handle)
    }
}

extension AsyncThrowingStream {
    @_silgen_name("$sScs10makeStream2of8throwing15bufferingPolicyScsyxs5Error_pG6stream_Scs12ContinuationVyxsAE_p_G12continuationtxm_sAE_pmAI09BufferingF0OyxsAE_p__GtsAE_pRs_rlFZ")
    public static func omniStream(
        of type: Element.Type,
        throwing errorType: Failure.Type,
        bufferingPolicy policy: Continuation.BufferingPolicy
    ) -> (stream: AsyncThrowingStream, continuation: Continuation) where Failure == any Error {
        var handle: Continuation!
        let stream = AsyncThrowingStream(type, bufferingPolicy: policy) { handle = $0 }
        return (stream, handle)
    }
}
