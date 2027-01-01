// Test-only synchronous ObservableObjectPublisher shape. Used to drive the
// actual playback generation/cancellation code on Linux. No SwiftUI or
// Combine scheduling behavior is reproduced.
public protocol ObservableObject: AnyObject {}

public final class AnyCancellable {
    private var cancelAction: (() -> Void)?
    public init(_ cancel: @escaping () -> Void) { cancelAction = cancel }
    public func cancel() { cancelAction?(); cancelAction = nil }
    deinit { cancel() }
}

public final class ObservableObjectPublisher {
    private var next = 0
    private var observers: [Int: (()) -> Void] = [:]
    public init() {}

    public func send() {
        // Copy observers before invoking to allow reentrant subscribe/cancel.
        for observer in Array(observers.values) { observer(()) }
    }

    public func sink(receiveValue: @escaping (()) -> Void) -> AnyCancellable {
        next += 1
        let id = next
        observers[id] = receiveValue
        return AnyCancellable { [weak self] in self?.observers.removeValue(forKey: id) }
    }
}
