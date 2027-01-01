// Host-only test of the actual pure session helper. These are opaque members
// of a test set, not UIKey/UIPress objects, hardware input or UIKit events.
private enum SessionMember: Hashable { case a, b, c, unrelated }

@main
struct KeyPressSequenceBatchAcceptanceTest {
    static func main() {
        var session = KeyPressSequence<SessionMember>()

        func requireHeld(_ expected: Set<SessionMember>) {
            for member in [SessionMember.a, .b, .c, .unrelated] {
                precondition(session.contains(member) == expected.contains(member),
                             "unexpected admitted session member: \(member)")
            }
        }

        // Mixed known/unknown release must remove only the known member;
        // already recognized sequence stays active even if that up was ignored.
        session.begin([.a, .b, .c])
        precondition(session.activity(handled: true, recognizing: false) == .began)
        precondition(session.end([.a, .unrelated], handled: false, recognizing: true) == .unchanged)
        requireHeld([.b, .c])
        precondition(session.activity(handled: true, recognizing: true) == .changed)
        precondition(session.end([.b, .c, .unrelated], handled: false, recognizing: true) == .ended)
        requireHeld([])

        // Up-only: the only handled action can be a single batched release
        // of both admitted keys. No artificial intermediate recognition.
        session.reset()
        session.begin([.a, .b])
        precondition(session.activity(handled: false, recognizing: false) == .unchanged)
        precondition(session.end([.a, .b, .unrelated], handled: true, recognizing: false) == .ended)
        requireHeld([])

        // An entirely ignored pair ends failed; an empty/unknown action
        // cannot recognize another session merely from the handled flag.
        session.reset()
        session.begin([.a, .b])
        precondition(session.end([.a, .b], handled: false, recognizing: false) == .failed)
        requireHeld([])
        precondition(session.activity(handled: true, recognizing: false) == .unchanged)
        precondition(session.end([.unrelated], handled: true, recognizing: false) == .unchanged)
        precondition(session.cancel([.unrelated], recognizing: true) == .unchanged)

        // Unknown/duplicate cancel and mixed partial cancel leave independent
        // held members untouched; releasing the entire remainder terminates.
        session.reset()
        session.begin([.a, .b, .c])
        precondition(session.cancel([.unrelated], recognizing: true) == .unchanged)
        requireHeld([.a, .b, .c])
        precondition(session.cancel([.a, .unrelated], recognizing: true) == .unchanged)
        requireHeld([.b, .c])
        precondition(session.cancel([.a], recognizing: true) == .unchanged)
        precondition(session.cancel([.b, .c, .unrelated], recognizing: true) == .cancelled)
        requireHeld([])

        // Reset mid-sequence discards every held key. A stale release must
        // not end a subsequent session for a different key.
        session.begin([.a, .b])
        session.reset()
        requireHeld([])
        session.begin([.c])
        precondition(session.end([.a, .b], handled: true, recognizing: true) == .unchanged)
        requireHeld([.c])
        precondition(session.activity(handled: true, recognizing: false) == .began)
        precondition(session.end([.c], handled: true, recognizing: true) == .ended)
        requireHeld([])

        print("KEYPRESS_SEQUENCE_BATCH_PASS known_unknown=isolated release_all=ended cancel_all=cancelled ignored_all=failed reset=fresh")
    }
}
