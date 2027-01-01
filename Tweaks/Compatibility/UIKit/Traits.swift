import ObjectiveC
import CoreGraphics
import Foundation
import OmniKitTraitBridge

public protocol UITraitDefinition {
    associatedtype Value
    static var defaultValue: Self.Value { get }
    static var identifier: String { get }
    static var name: String { get }
    static var affectsColorAppearance: Bool { get }
    static var _defaultValueRepresentsUnspecified: Bool { get }
    static var _isPrivate: Bool { get }
}

public typealias UITrait = any UITraitDefinition.Type

extension UITraitDefinition {
    public static var identifier: String { String(reflecting: Self.self) }
    public static var name: String { String(describing: Self.self) }
    public static var affectsColorAppearance: Bool { false }
    public static var _defaultValueRepresentsUnspecified: Bool { false }
    public static var _isPrivate: Bool { false }
}

public protocol _UICustomRawRepresentableTraitDefinition: UITraitDefinition {
    associatedtype _CustomRawValue
    static func _customRawValue(for value: Self.Value) -> Self._CustomRawValue
    static func _value(from customRawValue: Self._CustomRawValue) -> Self.Value?
}

public protocol UIMutableTraits {
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == CGFloat { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == CGFloat? { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Double { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Double? { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Int { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Int? { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Bool { get set }
    subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value { get set }
    subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value where T._CustomRawValue == CGFloat { get set }
    subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value where T._CustomRawValue == Double { get set }
    subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value where T._CustomRawValue == Int { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable, T.Value.RawValue == CGFloat { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable, T.Value.RawValue == Double { get set }
    subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable, T.Value.RawValue == Int { get set }
}

public struct UITraitDisplayScale: UITraitDefinition {
    public typealias Value = CGFloat
    public static let defaultValue: CGFloat = 0.0
    public static let name: String = "DisplayScale"
    public static let identifier: String = "com.apple.UIKit.UITraitDisplayScale"
    public static let affectsColorAppearance: Bool = false
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitLayoutDirection: UITraitDefinition {
    public typealias Value = UITraitEnvironmentLayoutDirection
    public static let defaultValue: UITraitEnvironmentLayoutDirection = .unspecified
    public static let name: String = "LayoutDirection"
    public static let identifier: String = "com.apple.UIKit.UITraitLayoutDirection"
    public static let affectsColorAppearance: Bool = false
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitVerticalSizeClass: UITraitDefinition {
    public typealias Value = UIUserInterfaceSizeClass
    public static let defaultValue: UIUserInterfaceSizeClass = .unspecified
    public static let name: String = "VerticalSizeClass"
    public static let identifier: String = "com.apple.UIKit.UITraitVerticalSizeClass"
    public static let affectsColorAppearance: Bool = false
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitHorizontalSizeClass: UITraitDefinition {
    public typealias Value = UIUserInterfaceSizeClass
    public static let defaultValue: UIUserInterfaceSizeClass = .unspecified
    public static let name: String = "HorizontalSizeClass"
    public static let identifier: String = "com.apple.UIKit.UITraitHorizontalSizeClass"
    public static let affectsColorAppearance: Bool = false
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitUserInterfaceStyle: UITraitDefinition {
    public typealias Value = UIUserInterfaceStyle
    public static let defaultValue: UIUserInterfaceStyle = .unspecified
    public static let name: String = "UserInterfaceStyle"
    public static let identifier: String = "com.apple.UIKit.UITraitUserInterfaceStyle"
    public static let affectsColorAppearance: Bool = true
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitPreferredContentSizeCategory: UITraitDefinition {
    public typealias Value = UIContentSizeCategory
    public static let defaultValue: UIContentSizeCategory = .unspecified
    public static let name: String = "PreferredContentSizeCategory"
    public static let identifier: String = "com.apple.UIKit.UITraitPreferredContentSizeCategory"
    public static let affectsColorAppearance: Bool = false
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitActiveAppearance: UITraitDefinition {
    public typealias Value = UIUserInterfaceActiveAppearance
    public static let defaultValue: UIUserInterfaceActiveAppearance = .unspecified
    public static let name: String = "ActiveAppearance"
    public static let identifier: String = "com.apple.UIKit.UITraitActiveAppearance"
    public static let affectsColorAppearance: Bool = true
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitLegibilityWeight: UITraitDefinition {
    public typealias Value = UILegibilityWeight
    public static let defaultValue: UILegibilityWeight = .unspecified
    public static let name: String = "LegibilityWeight"
    public static let identifier: String = "com.apple.UIKit.UITraitLegibilityWeight"
    public static let affectsColorAppearance: Bool = false
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitAccessibilityContrast: UITraitDefinition {
    public typealias Value = UIAccessibilityContrast
    public static let defaultValue: UIAccessibilityContrast = .unspecified
    public static let name: String = "AccessibilityContrast"
    public static let identifier: String = "com.apple.UIKit.UITraitAccessibilityContrast"
    public static let affectsColorAppearance: Bool = true
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitSceneCaptureState: UITraitDefinition {
    public typealias Value = UISceneCaptureState
    public static let defaultValue: UISceneCaptureState = .unspecified
    public static let name: String = "SceneCaptureState"
    public static let identifier: String = "com.apple.UIKit.UITraitSceneCaptureState"
    public static let affectsColorAppearance: Bool = false
    public static let _defaultValueRepresentsUnspecified: Bool = true
    public static let _isPrivate: Bool = false
}

public struct UITraitResolvesNaturalAlignmentWithBaseWritingDirection: UITraitDefinition {
    public typealias Value = Bool
    public static let defaultValue: Bool = false
    public static let name: String = "ResolvesNaturalAlignmentWithBaseWritingDirection"
    public static let identifier: String = "com.apple.UIKit.UITraitResolvesNaturalAlignmentWithBaseWritingDirection"
    public static let affectsColorAppearance: Bool = false
    public static let _defaultValueRepresentsUnspecified: Bool = false
    public static let _isPrivate: Bool = true
}

extension UIMutableTraits {
    public var displayScale: CGFloat {
        get { self[UITraitDisplayScale.self] }
        set { self[UITraitDisplayScale.self] = newValue }
    }
    public var layoutDirection: UITraitEnvironmentLayoutDirection {
        get { self[UITraitLayoutDirection.self] }
        set { self[UITraitLayoutDirection.self] = newValue }
    }
    public var verticalSizeClass: UIUserInterfaceSizeClass {
        get { self[UITraitVerticalSizeClass.self] }
        set { self[UITraitVerticalSizeClass.self] = newValue }
    }
    public var horizontalSizeClass: UIUserInterfaceSizeClass {
        get { self[UITraitHorizontalSizeClass.self] }
        set { self[UITraitHorizontalSizeClass.self] = newValue }
    }
    public var userInterfaceStyle: UIUserInterfaceStyle {
        get { self[UITraitUserInterfaceStyle.self] }
        set { self[UITraitUserInterfaceStyle.self] = newValue }
    }
    public var preferredContentSizeCategory: UIContentSizeCategory {
        get { self[UITraitPreferredContentSizeCategory.self] }
        set { self[UITraitPreferredContentSizeCategory.self] = newValue }
    }
    public var activeAppearance: UIUserInterfaceActiveAppearance {
        get { self[UITraitActiveAppearance.self] }
        set { self[UITraitActiveAppearance.self] = newValue }
    }
    public var legibilityWeight: UILegibilityWeight {
        get { self[UITraitLegibilityWeight.self] }
        set { self[UITraitLegibilityWeight.self] = newValue }
    }
    public var accessibilityContrast: UIAccessibilityContrast {
        get { self[UITraitAccessibilityContrast.self] }
        set { self[UITraitAccessibilityContrast.self] = newValue }
    }
    public var sceneCaptureState: UISceneCaptureState {
        get { self[UITraitSceneCaptureState.self] }
        set { self[UITraitSceneCaptureState.self] = newValue }
    }
    public var resolvesNaturalAlignmentWithBaseWritingDirection: Bool {
        get { self[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self] }
        set { self[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self] = newValue }
    }
}

private var customTraitsKey: UInt8 = 0
private var traitOverridesKey: UInt8 = 0

private final class CustomTraitStorage: NSObject {
    var values: [ObjectIdentifier: Any]
    init(_ values: [ObjectIdentifier: Any] = [:]) {
        self.values = values
    }
}

private func customTraits(for collection: UITraitCollection) -> [ObjectIdentifier: Any] {
    (objc_getAssociatedObject(collection, &customTraitsKey) as? CustomTraitStorage)?.values ?? [:]
}

private func setCustomTraits(_ values: [ObjectIdentifier: Any], on collection: UITraitCollection) {
    if values.isEmpty {
        objc_setAssociatedObject(collection, &customTraitsKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    } else {
        objc_setAssociatedObject(collection, &customTraitsKey, CustomTraitStorage(values), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}

private func builtInValue<T: UITraitDefinition>(of trait: T.Type, from collection: UITraitCollection) -> T.Value? {
    switch ObjectIdentifier(trait) {
    case ObjectIdentifier(UITraitDisplayScale.self): return collection.displayScale as? T.Value
    case ObjectIdentifier(UITraitLayoutDirection.self): return collection.layoutDirection as? T.Value
    case ObjectIdentifier(UITraitVerticalSizeClass.self): return collection.verticalSizeClass as? T.Value
    case ObjectIdentifier(UITraitHorizontalSizeClass.self): return collection.horizontalSizeClass as? T.Value
    case ObjectIdentifier(UITraitUserInterfaceStyle.self): return collection.userInterfaceStyle as? T.Value
    case ObjectIdentifier(UITraitPreferredContentSizeCategory.self): return collection.preferredContentSizeCategory as? T.Value
    case ObjectIdentifier(UITraitActiveAppearance.self): return collection.activeAppearance as? T.Value
    case ObjectIdentifier(UITraitLegibilityWeight.self): return collection.legibilityWeight as? T.Value
    case ObjectIdentifier(UITraitAccessibilityContrast.self): return collection.accessibilityContrast as? T.Value
    default: return nil
    }
}

public struct UITraitOverrides: UIMutableTraits {
    internal var values: [ObjectIdentifier: Any] = [:]
    internal var baseCollection: UITraitCollection?

    internal init(baseCollection: UITraitCollection? = nil, values: [ObjectIdentifier: Any] = [:]) {
        self.baseCollection = baseCollection
        self.values = values
    }

    public func contains(_ trait: UITrait) -> Bool {
        values[ObjectIdentifier(trait)] != nil
    }

    public mutating func remove(_ trait: UITrait) {
        values.removeValue(forKey: ObjectIdentifier(trait))
    }

    private func getValue<T: UITraitDefinition>(_ trait: T.Type) -> T.Value {
        // Casting a missing dictionary entry to Optional<T> can itself
        // succeed. Test membership before unboxing an explicitly stored nil.
        if let entry = values[ObjectIdentifier(trait)], let stored = entry as? T.Value {
            return stored
        }
        if let baseCollection, let builtIn = builtInValue(of: trait, from: baseCollection) {
            return builtIn
        }
        return T.defaultValue
    }

    private mutating func setValue<T: UITraitDefinition>(_ trait: T.Type, to newValue: T.Value) {
        values.updateValue(newValue, forKey: ObjectIdentifier(trait))
    }

    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == CGFloat {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == CGFloat? {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Double {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Double? {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Int {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Int? {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Bool {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value where T._CustomRawValue == CGFloat {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value where T._CustomRawValue == Double {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value where T._CustomRawValue == Int {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable, T.Value.RawValue == CGFloat {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable, T.Value.RawValue == Double {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable, T.Value.RawValue == Int {
        get { getValue(trait) }
        set { setValue(trait, to: newValue) }
    }
}

private final class TraitOverridesBox: NSObject {
    var overrides: UITraitOverrides
    var previousStyle: UIUserInterfaceStyle?
    // Non-nil only when the adapter assigned this exact semantic attribute
    // to an originally unspecified UIView. Explicit caller semantics win.
    var ownedLayoutSemantic: UISemanticContentAttribute?
    init(_ overrides: UITraitOverrides) {
        self.overrides = overrides
    }
}

private func forcedSemantic(for direction: UITraitEnvironmentLayoutDirection?) -> UISemanticContentAttribute? {
    switch direction {
    case .leftToRight?: return .forceLeftToRight
    case .rightToLeft?: return .forceRightToLeft
    default: return nil
    }
}

private func layoutSemanticTransition(
    previous: UITraitEnvironmentLayoutDirection?, requested: UITraitEnvironmentLayoutDirection?,
    current: UISemanticContentAttribute, owned: UISemanticContentAttribute?
) -> (owned: UISemanticContentAttribute?, assignment: UISemanticContentAttribute?) {
    let target = forcedSemantic(for: requested)
    if let owned, current == owned {
        // Only restore the attribute that this adapter actually changed.
        guard let target else { return (nil, .unspecified) }
        return (target, target == current ? nil : target)
    }
    // A changed native attribute relinquishes ownership. A fresh concrete
    // request can act only on a view with no explicit content semantics.
    guard current == .unspecified, previous != requested, let target else {
        return (nil, nil)
    }
    return (target, target)
}

private func getOverrides(on object: AnyObject) -> UITraitOverrides {
    (objc_getAssociatedObject(object, &traitOverridesKey) as? TraitOverridesBox)?.overrides ?? UITraitOverrides()
}

@discardableResult
private func setOverrides(
    _ overrides: UITraitOverrides, on object: AnyObject, currentStyle: UIUserInterfaceStyle? = nil
) -> UIUserInterfaceStyle? {
    let old = objc_getAssociatedObject(object, &traitOverridesKey) as? TraitOverridesBox
    let box = TraitOverridesBox(overrides)
    box.ownedLayoutSemantic = old?.ownedLayoutSemantic
    let key = ObjectIdentifier(UITraitUserInterfaceStyle.self)
    let previous = old?.overrides.values[key] as? UIUserInterfaceStyle
    let next = overrides.values[key] as? UIUserInterfaceStyle
    // A native assignment made after our override belongs to the caller.
    // Do not undo it when an unrelated trait is edited or the override ends.
    let original = currentStyle == previous ? old?.previousStyle : currentStyle
    if next != nil { box.previousStyle = original }
    objc_setAssociatedObject(object, &traitOverridesKey, box, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    guard previous != next else { return nil }
    return next ?? original
}

extension UITraitCollection {
    private func valueForTrait<T: UITraitDefinition>(_ trait: T.Type) -> T.Value {
        if let entry = customTraits(for: self)[ObjectIdentifier(trait)], let stored = entry as? T.Value {
            return stored
        }
        if let builtIn = builtInValue(of: trait, from: self) {
            return builtIn
        }
        return T.defaultValue
    }

    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == CGFloat {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == CGFloat? {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Double {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Double? {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Int {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Int? {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value == Bool {
        valueForTrait(trait)
    }
    public subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value {
        valueForTrait(trait)
    }
    public subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value where T._CustomRawValue == CGFloat {
        valueForTrait(trait)
    }
    public subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value where T._CustomRawValue == Double {
        valueForTrait(trait)
    }
    public subscript<T: _UICustomRawRepresentableTraitDefinition>(trait: T.Type) -> T.Value where T._CustomRawValue == Int {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable, T.Value.RawValue == CGFloat {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable, T.Value.RawValue == Double {
        valueForTrait(trait)
    }
    public subscript<T: UITraitDefinition>(trait: T.Type) -> T.Value where T.Value: RawRepresentable, T.Value.RawValue == Int {
        valueForTrait(trait)
    }

    public func modifyingTraits(_ mutations: (_ mutableTraits: inout any UIMutableTraits) -> Void) -> UITraitCollection {
        var mutable: any UIMutableTraits = UITraitOverrides(baseCollection: self, values: customTraits(for: self))
        mutations(&mutable)
        guard let updated = mutable as? UITraitOverrides else { return self }

        var parts: [UITraitCollection] = [self]
        var extras = updated.values
        if let scale = extras.removeValue(forKey: ObjectIdentifier(UITraitDisplayScale.self)) as? CGFloat {
            parts.append(UITraitCollection(displayScale: scale))
        }
        if let direction = extras.removeValue(forKey: ObjectIdentifier(UITraitLayoutDirection.self)) as? UITraitEnvironmentLayoutDirection {
            parts.append(UITraitCollection(layoutDirection: direction))
        }
        if let vertical = extras.removeValue(forKey: ObjectIdentifier(UITraitVerticalSizeClass.self)) as? UIUserInterfaceSizeClass {
            parts.append(UITraitCollection(verticalSizeClass: vertical))
        }
        if let horizontal = extras.removeValue(forKey: ObjectIdentifier(UITraitHorizontalSizeClass.self)) as? UIUserInterfaceSizeClass {
            parts.append(UITraitCollection(horizontalSizeClass: horizontal))
        }
        if let style = extras.removeValue(forKey: ObjectIdentifier(UITraitUserInterfaceStyle.self)) as? UIUserInterfaceStyle {
            parts.append(UITraitCollection(userInterfaceStyle: style))
        }
        if let category = extras.removeValue(forKey: ObjectIdentifier(UITraitPreferredContentSizeCategory.self)) as? UIContentSizeCategory {
            parts.append(UITraitCollection(preferredContentSizeCategory: category))
        }
        if let active = extras.removeValue(forKey: ObjectIdentifier(UITraitActiveAppearance.self)) as? UIUserInterfaceActiveAppearance {
            parts.append(UITraitCollection(activeAppearance: active))
        }
        if let weight = extras.removeValue(forKey: ObjectIdentifier(UITraitLegibilityWeight.self)) as? UILegibilityWeight {
            parts.append(UITraitCollection(legibilityWeight: weight))
        }
        if let contrast = extras.removeValue(forKey: ObjectIdentifier(UITraitAccessibilityContrast.self)) as? UIAccessibilityContrast {
            parts.append(UITraitCollection(accessibilityContrast: contrast))
        }
        // UIKit 16 returns the input object when merging a single collection.
        // Never attach modified values to a collection owned by another view.
        if parts.count == 1 {
            parts.append(UITraitCollection())
        }
        let merged = UITraitCollection(traitsFrom: parts)
        setCustomTraits(extras, on: merged)
        return merged
    }
}

extension UIView {
    @MainActor
    public var traitOverrides: UITraitOverrides {
        get { getOverrides(on: self) }
        set {
            let directionKey = ObjectIdentifier(UITraitLayoutDirection.self)
            let previousBox = objc_getAssociatedObject(self, &traitOverridesKey) as? TraitOverridesBox
            let previous = previousBox?.overrides.values[directionKey] as? UITraitEnvironmentLayoutDirection
            let requested = newValue.values[directionKey] as? UITraitEnvironmentLayoutDirection
            let semanticBeforeStyle = semanticContentAttribute
            if let style = setOverrides(newValue, on: self, currentStyle: overrideUserInterfaceStyle) {
                overrideUserInterfaceStyle = style
            }
            // UIKit may deliver a style change synchronously. An intervening
            // direction mutation or explicit native assignment must win.
            guard let box = objc_getAssociatedObject(self, &traitOverridesKey) as? TraitOverridesBox,
                  (box.overrides.values[directionKey] as? UITraitEnvironmentLayoutDirection) == requested else { return }
            let current = semanticContentAttribute
            if current != semanticBeforeStyle && current != box.ownedLayoutSemantic {
                box.ownedLayoutSemantic = nil
                return
            }
            let transition = layoutSemanticTransition(previous: previous, requested: requested,
                                                      current: current, owned: box.ownedLayoutSemantic)
            box.ownedLayoutSemantic = transition.owned
            if let semantic = transition.assignment {
                semanticContentAttribute = semantic
            }
        }
    }
}

extension UIViewController {
    @MainActor
    public var traitOverrides: UITraitOverrides {
        get { getOverrides(on: self) }
        set {
            if let style = setOverrides(newValue, on: self, currentStyle: overrideUserInterfaceStyle) {
                overrideUserInterfaceStyle = style
            }
        }
    }
}

extension UIWindowScene {
    @MainActor
    public var traitOverrides: UITraitOverrides {
        get { getOverrides(on: self) }
        set { setOverrides(newValue, on: self) }
    }
}
