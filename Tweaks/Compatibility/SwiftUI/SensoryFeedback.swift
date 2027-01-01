import SwiftUI
import UIKit

public struct SensoryFeedback: Equatable, Sendable {
    private enum Pattern: Equatable, Sendable {
        case success, warning, error, selection, increase, decrease, start, stop, alignment, levelChange, pathComplete
        case weight(Weight, Double)
        case flexibility(Flexibility, Double)
    }

    private let pattern: Pattern

    public struct Weight: Equatable, Sendable {
        fileprivate let style: UIImpactFeedbackGenerator.FeedbackStyle
        public static let light = Self(style: .light)
        public static let medium = Self(style: .medium)
        public static let heavy = Self(style: .heavy)
    }

    public struct Flexibility: Equatable, Sendable {
        fileprivate let style: UIImpactFeedbackGenerator.FeedbackStyle
        public static let rigid = Self(style: .rigid)
        public static let solid = Self(style: .medium)
        public static let soft = Self(style: .soft)
    }

    public static let success = Self(pattern: .success)
    public static let warning = Self(pattern: .warning)
    public static let error = Self(pattern: .error)
    public static let selection = Self(pattern: .selection)
    public static let increase = Self(pattern: .increase)
    public static let decrease = Self(pattern: .decrease)
    public static let start = Self(pattern: .start)
    public static let stop = Self(pattern: .stop)
    public static let alignment = Self(pattern: .alignment)
    public static let levelChange = Self(pattern: .levelChange)
    public static let pathComplete = Self(pattern: .pathComplete)
    public static let impact = impact(weight: .medium)

    public static func impact(weight: Weight = .medium, intensity: Double = 1) -> Self {
        Self(pattern: .weight(weight, min(1, max(0, intensity))))
    }

    public static func impact(flexibility: Flexibility, intensity: Double = 1) -> Self {
        Self(pattern: .flexibility(flexibility, min(1, max(0, intensity))))
    }

    @MainActor
    fileprivate func play() {
        switch pattern {
        case .success, .pathComplete:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .selection, .alignment, .levelChange:
            UISelectionFeedbackGenerator().selectionChanged()
        case .increase, .start:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .decrease, .stop:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case let .weight(weight, intensity):
            UIImpactFeedbackGenerator(style: weight.style).impactOccurred(intensity: intensity)
        case let .flexibility(flexibility, intensity):
            UIImpactFeedbackGenerator(style: flexibility.style).impactOccurred(intensity: intensity)
        }
    }
}

public extension View {
    func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T) -> some View {
        sensoryFeedback(trigger: trigger) { _, _ in feedback }
    }

    func sensoryFeedback<T: Equatable>(
        _ feedback: SensoryFeedback, trigger: T, condition: @escaping (T, T) -> Bool
    ) -> some View {
        sensoryFeedback(trigger: trigger) { old, new in condition(old, new) ? feedback : nil }
    }

    func sensoryFeedback<T: Equatable>(
        trigger: T, _ feedback: @escaping (T, T) -> SensoryFeedback?
    ) -> some View {
        modifier(TwoValueOnChange(value: trigger, initial: false) { old, new in
            guard let selected = feedback(old, new) else { return }
            DispatchQueue.main.async { selected.play() }
        })
    }
}
