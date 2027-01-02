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

        let checked = verifyTransitionTable()
        print("KEYPRESS_SEQUENCE_BATCH_PASS known_unknown=isolated release_all=ended cancel_all=cancelled ignored_all=failed reset=fresh")
        print("KEYPRESS_SEQUENCE_TRANSITION_TABLE_PASS cases=\(checked)")
    }

    // An independent four-bit model exhausts every held/incoming subset.
    // In particular, incoming batches can overlap the held set without
    // being identical, and a cancellation can occur before recognition.
    // Recognition is supplied by the caller; this is not a UIKit event or
    // reentrant handler test.
    private static func verifyTransitionTable() -> Int {
        let members: [SessionMember] = [.a, .b, .c, .unrelated]
        let allMasks = 0..<(1 << members.count)
        var cases = 0

        func membersFor(_ mask: Int) -> Set<SessionMember> {
            Set(members.enumerated().compactMap { index, member in
                mask & (1 << index) != 0 ? member : nil
            })
        }

        func checkHeld(_ session: KeyPressSequence<SessionMember>, mask: Int, label: String) {
            for (index, member) in members.enumerated() {
                let expected = mask & (1 << index) != 0
                precondition(session.contains(member) == expected, "\(label): held mask mismatch for \(member)")
            }
        }

        for heldMask in allMasks {
            var seed = KeyPressSequence<SessionMember>()
            seed.begin(membersFor(heldMask))

            // Reset is independent of the number of admitted keys. A stale
            // release can no longer terminate or recognize a session.
            var cleared = seed
            cleared.reset()
            checkHeld(cleared, mask: 0, label: "reset \(heldMask)")
            precondition(cleared.end(membersFor(heldMask), handled: true, recognizing: true) == .unchanged)
            checkHeld(cleared, mask: 0, label: "stale release after reset \(heldMask)")
            cases += 1

            for handled in [false, true] {
                for recognizing in [false, true] {
                    let expected: KeyPressTransition = !handled || heldMask == 0 ? .unchanged :
                        (recognizing ? .changed : .began)
                    precondition(seed.activity(handled: handled, recognizing: recognizing) == expected,
                                 "activity \(heldMask), handled=\(handled), recognizing=\(recognizing)")
                    checkHeld(seed, mask: heldMask, label: "activity \(heldMask)")
                    cases += 1
                }
            }

            for incomingMask in allMasks {
                let incoming = membersFor(incomingMask)
                let label = "held=\(heldMask), incoming=\(incomingMask)"

                var begun = seed
                begun.begin(incoming)
                checkHeld(begun, mask: heldMask | incomingMask, label: "begin \(label)")
                // Repeated or overlapping begin batches are idempotent.
                begun.begin(incoming)
                checkHeld(begun, mask: heldMask | incomingMask, label: "duplicate begin \(label)")
                cases += 1

                let remainingMask = heldMask & ~incomingMask
                let removesHeld = heldMask != remainingMask
                let finalRelease = removesHeld && remainingMask == 0
                for recognizing in [false, true] {
                    var cancelled = seed
                    let expected: KeyPressTransition = finalRelease ?
                        (recognizing ? .cancelled : .failed) : .unchanged
                    precondition(cancelled.cancel(incoming, recognizing: recognizing) == expected,
                                 "cancel \(label), recognizing=\(recognizing)")
                    checkHeld(cancelled, mask: remainingMask, label: "cancel \(label)")
                    precondition(cancelled.cancel(incoming, recognizing: recognizing) == .unchanged,
                                 "duplicate cancel \(label)")
                    checkHeld(cancelled, mask: remainingMask, label: "duplicate cancel \(label)")
                    cases += 1

                    for handled in [false, true] {
                        var ended = seed
                        let expected: KeyPressTransition
                        switch (removesHeld, finalRelease, handled, recognizing) {
                        case (false, _, _, _): expected = .unchanged
                        case (true, true, false, false): expected = .failed
                        case (true, true, _, _): expected = .ended
                        case (true, false, true, false): expected = .began
                        case (true, false, true, true): expected = .changed
                        case (true, false, false, _): expected = .unchanged
                        }
                        precondition(ended.end(incoming, handled: handled, recognizing: recognizing) == expected,
                                     "end \(label), handled=\(handled), recognizing=\(recognizing)")
                        checkHeld(ended, mask: remainingMask, label: "end \(label)")
                        precondition(ended.end(incoming, handled: true, recognizing: recognizing) == .unchanged,
                                     "duplicate end \(label)")
                        checkHeld(ended, mask: remainingMask, label: "duplicate end \(label)")
                        cases += 1
                    }
                }
                checkHeld(seed, mask: heldMask, label: "independent seed \(label)")
            }
        }
        return cases
    }
}
