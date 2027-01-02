// Names-only declaration model for the Linux compiler. Keeping declarations
// of Date and FormatStyle in the module named Foundation allows the compiler
// to produce/validate the same substitution context as the provider. The
// runtime neighbor test separately uses actual corelibs Foundation.Date.
// Never link or run an implementation from this model on iOS.
public protocol FormatStyle: Codable, Hashable {
    associatedtype FormatInput
    associatedtype FormatOutput
    func format(_ value: FormatInput) -> FormatOutput
}

public struct Date: Comparable {
    public static let distantPast = Date(timeIntervalSinceReferenceDate: -1e10)
    public static let distantFuture = Date(timeIntervalSinceReferenceDate: 1e10)
    public var timeIntervalSinceReferenceDate: Double
    public init(timeIntervalSinceReferenceDate: Double) {
        self.timeIntervalSinceReferenceDate = timeIntervalSinceReferenceDate
    }
    public static func < (lhs: Date, rhs: Date) -> Bool {
        lhs.timeIntervalSinceReferenceDate < rhs.timeIntervalSinceReferenceDate
    }
}
