// Use the SDK back-deployment of Actor.assertIsolated. As on Apple
// platforms this is a debug assertion and preserves lazy messages.
extension GlobalActor {
    @_silgen_name("$ss11GlobalActorPsE14assertIsolated_4file4lineySSyXK_s12StaticStringVSutFZ")
    public static func omniAssertIsolated(
        _ message: @autoclosure () -> String, file: StaticString, line: UInt
    ) {
        Self.shared.assertIsolated(message(), file: file, line: line)
    }
}
