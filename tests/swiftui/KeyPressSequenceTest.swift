@main
struct KeyPressSequenceTest {
    static func main() {
        var sequence = KeyPressSequence<Int>()
        // Single-key behavior remains down/repeat then final release.
        sequence.begin([0])
        precondition(sequence.activity(handled: true, recognizing: false) == .began)
        precondition(sequence.activity(handled: true, recognizing: true) == .changed)
        precondition(sequence.end([0], handled: true, recognizing: true) == .ended)
        precondition(!sequence.contains(0))
        sequence.begin([0])
        precondition(sequence.activity(handled: false, recognizing: false) == .unchanged)
        precondition(sequence.end([0], handled: true, recognizing: false) == .ended)
        sequence.reset()

        sequence.begin([1, 2])
        precondition(sequence.activity(handled: true, recognizing: false) == .began)
        precondition(sequence.contains(1) && sequence.contains(2))
        precondition(sequence.end([1], handled: true, recognizing: true) == .changed)
        precondition(!sequence.contains(1) && sequence.contains(2))
        precondition(sequence.activity(handled: true, recognizing: true) == .changed)
        precondition(sequence.end([2], handled: true, recognizing: true) == .ended)
        precondition(!sequence.contains(2))

        // Up-only: begin is admitted but no action was requested. The
        // first release may recognize while another key remains held.
        sequence.reset()
        sequence.begin([3, 4])
        precondition(sequence.activity(handled: false, recognizing: false) == .unchanged)
        precondition(sequence.end([3], handled: true, recognizing: false) == .began)
        precondition(sequence.end([4], handled: true, recognizing: true) == .ended)

        // Ignored key events must not recognize or consume prematurely.
        sequence.reset()
        sequence.begin([5, 6])
        precondition(sequence.end([5], handled: false, recognizing: false) == .unchanged)
        precondition(sequence.end([6], handled: false, recognizing: false) == .failed)

        // Partial cancellation/unknown release must not stop another key.
        sequence.reset()
        sequence.begin([7, 8])
        precondition(sequence.activity(handled: true, recognizing: false) == .began)
        precondition(sequence.cancel([7], recognizing: true) == .unchanged)
        precondition(sequence.end([999], handled: false, recognizing: true) == .unchanged)
        precondition(sequence.contains(8) && !sequence.contains(7))
        precondition(sequence.activity(handled: true, recognizing: true) == .changed)
        precondition(sequence.end([8], handled: false, recognizing: true) == .ended)

        sequence.reset()
        sequence.begin([9])
        precondition(sequence.activity(handled: true, recognizing: false) == .began)
        precondition(sequence.cancel([9], recognizing: true) == .cancelled)
        sequence.reset()
        sequence.begin([10])
        precondition(sequence.cancel([10], recognizing: false) == .failed)
        precondition(!sequence.contains(10))

        // A hardware repeat can reuse the same physical key usage without
        // making the session require two releases.
        sequence.reset()
        sequence.begin([11])
        sequence.begin([11])
        precondition(sequence.end([11], handled: true, recognizing: true) == .ended)
        sequence.reset()
        precondition(sequence.end([11], handled: true, recognizing: false) == .unchanged)
        print("KEYPRESS_SEQUENCE_PASS single=preserved overlap=continues up_only=recognized ignored=failed partial_cancel=continues duplicate=once reset=cleared")
    }
}
