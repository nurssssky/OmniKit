import SwiftUI

// The SDK returns a concrete ModifiedContent even for disabled modifiers.
// An empty trait set leaves existing traits alone. Chained calls can reuse
// their existing attachment without adding a second accessibility element.
public extension View {
    func accessibilityLabel(_ label: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityLabel(label) : accessibilityAddTraits([])
    }

    func accessibilityLabel(_ label: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityLabel(label) : accessibilityAddTraits([])
    }

    @_disfavoredOverload
    func accessibilityLabel<S: StringProtocol>(_ label: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityLabel(label) : accessibilityAddTraits([])
    }

    func accessibilityHint(_ hint: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityHint(hint) : accessibilityAddTraits([])
    }

    func accessibilityHint(_ hint: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityHint(hint) : accessibilityAddTraits([])
    }

    @_disfavoredOverload
    func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityHint(hint) : accessibilityAddTraits([])
    }

    func accessibilityValue(_ value: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityValue(value) : accessibilityAddTraits([])
    }

    func accessibilityValue(_ value: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityValue(value) : accessibilityAddTraits([])
    }

    @_disfavoredOverload
    func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityValue(value) : accessibilityAddTraits([])
    }

    func accessibilityIdentifier(_ identifier: String, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityIdentifier(identifier) : accessibilityAddTraits([])
    }

    func accessibilityHidden(_ hidden: Bool, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityHidden(hidden) : accessibilityAddTraits([])
    }

    func accessibilityRespondsToUserInteraction(_ enabled: Bool, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityRespondsToUserInteraction(enabled) : accessibilityAddTraits([])
    }

    func accessibilityInputLabels(_ labels: [Text], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityInputLabels(labels) : accessibilityAddTraits([])
    }

    func accessibilityInputLabels(_ labels: [LocalizedStringKey], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityInputLabels(labels) : accessibilityAddTraits([])
    }

    @_disfavoredOverload
    func accessibilityInputLabels<S: StringProtocol>(_ labels: [S], isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityInputLabels(labels) : accessibilityAddTraits([])
    }

    func accessibilityActivationPoint(_ point: UnitPoint, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityActivationPoint(point) : accessibilityAddTraits([])
    }

    func accessibilityActivationPoint(_ point: CGPoint, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        isEnabled ? accessibilityActivationPoint(point) : accessibilityAddTraits([])
    }
}

public extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    func accessibilityLabel(_ label: Text, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityLabel(label) : self
    }

    func accessibilityLabel(_ label: LocalizedStringKey, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityLabel(label) : self
    }

    @_disfavoredOverload
    func accessibilityLabel<S: StringProtocol>(_ label: S, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityLabel(label) : self
    }

    func accessibilityHint(_ hint: Text, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityHint(hint) : self
    }

    func accessibilityHint(_ hint: LocalizedStringKey, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityHint(hint) : self
    }

    @_disfavoredOverload
    func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityHint(hint) : self
    }

    func accessibilityValue(_ value: Text, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityValue(value) : self
    }

    func accessibilityValue(_ value: LocalizedStringKey, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityValue(value) : self
    }

    @_disfavoredOverload
    func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityValue(value) : self
    }

    func accessibilityIdentifier(_ identifier: String, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityIdentifier(identifier) : self
    }

    func accessibilityHidden(_ hidden: Bool, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityHidden(hidden) : self
    }

    func accessibilityRespondsToUserInteraction(_ enabled: Bool, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityRespondsToUserInteraction(enabled) : self
    }

    func accessibilityInputLabels(_ labels: [Text], isEnabled: Bool) -> Self {
        isEnabled ? accessibilityInputLabels(labels) : self
    }

    func accessibilityInputLabels(_ labels: [LocalizedStringKey], isEnabled: Bool) -> Self {
        isEnabled ? accessibilityInputLabels(labels) : self
    }

    @_disfavoredOverload
    func accessibilityInputLabels<S: StringProtocol>(_ labels: [S], isEnabled: Bool) -> Self {
        isEnabled ? accessibilityInputLabels(labels) : self
    }

    func accessibilityActivationPoint(_ point: UnitPoint, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityActivationPoint(point) : self
    }

    func accessibilityActivationPoint(_ point: CGPoint, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityActivationPoint(point) : self
    }
}
