import ObjectiveC
import Foundation
import OmniKitTraitBridge

private final class OmniTraitChangeRegistration: NSObject, UITraitChangeRegistration {
    func copy(with zone: NSZone? = nil) -> Any {
        self
    }
}

// The token is an opaque cancellation identity, not ownership of a callback.
// Retaining it after unregistering or destroying the observed object must not
// extend the owner-associated registration entry and its closure captures.
private final class RegistrationEntry {
    let token: OmniTraitChangeRegistration
    let traits: [UITrait]
    let handler: (AnyObject, UITraitCollection) -> Void

    init(token: OmniTraitChangeRegistration, traits: [UITrait], handler: @escaping (AnyObject, UITraitCollection) -> Void) {
        self.token = token
        self.traits = traits
        self.handler = handler
    }
}

private var registrationsKey: UInt8 = 0

private final class RegistrationList: NSObject {
    var items: [RegistrationEntry] = []
}

private func registrationList(for object: AnyObject) -> RegistrationList {
    if let existing = objc_getAssociatedObject(object, &registrationsKey) as? RegistrationList {
        return existing
    }
    let list = RegistrationList()
    objc_setAssociatedObject(object, &registrationsKey, list, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    return list
}

private func unregister(_ registration: any UITraitChangeRegistration, on object: AnyObject) {
    guard let token = registration as? OmniTraitChangeRegistration,
          let list = objc_getAssociatedObject(object, &registrationsKey) as? RegistrationList else { return }
    // Removing an entry may release user captures whose deinitializers
    // register or unregister again. Keep the removed entry alive until the
    // array mutation has ended and the new list is visible to that code.
    guard let index = list.items.firstIndex(where: { $0.token === token }) else { return }
    let removed = list.items.remove(at: index)
    withExtendedLifetime(removed) {}
}

private func equal<T: Equatable>(_ value: T, _ other: Any) -> Bool {
    guard let typed = other as? T else { return false }
    return value == typed
}

private func changed<T: UITraitDefinition>(
    _ trait: T.Type, from previous: UITraitCollection, to current: UITraitCollection
) -> Bool {
    // UIKit's imported NS_ENUM values can compare statically by raw value
    // even when a legacy Swift runtime has no emitted Equatable conformance
    // to discover by dynamic cast. Compare the known built-ins using their
    // declared value types, then keep the conservative custom-trait fallback.
    switch ObjectIdentifier(trait) {
    case ObjectIdentifier(UITraitDisplayScale.self):
        return previous[UITraitDisplayScale.self] != current[UITraitDisplayScale.self]
    case ObjectIdentifier(UITraitLayoutDirection.self):
        return previous[UITraitLayoutDirection.self].rawValue != current[UITraitLayoutDirection.self].rawValue
    case ObjectIdentifier(UITraitVerticalSizeClass.self):
        return previous[UITraitVerticalSizeClass.self].rawValue != current[UITraitVerticalSizeClass.self].rawValue
    case ObjectIdentifier(UITraitHorizontalSizeClass.self):
        return previous[UITraitHorizontalSizeClass.self].rawValue != current[UITraitHorizontalSizeClass.self].rawValue
    case ObjectIdentifier(UITraitUserInterfaceStyle.self):
        return previous[UITraitUserInterfaceStyle.self].rawValue != current[UITraitUserInterfaceStyle.self].rawValue
    case ObjectIdentifier(UITraitPreferredContentSizeCategory.self):
        return previous[UITraitPreferredContentSizeCategory.self].rawValue != current[UITraitPreferredContentSizeCategory.self].rawValue
    case ObjectIdentifier(UITraitActiveAppearance.self):
        return previous[UITraitActiveAppearance.self].rawValue != current[UITraitActiveAppearance.self].rawValue
    case ObjectIdentifier(UITraitLegibilityWeight.self):
        return previous[UITraitLegibilityWeight.self].rawValue != current[UITraitLegibilityWeight.self].rawValue
    case ObjectIdentifier(UITraitAccessibilityContrast.self):
        return previous[UITraitAccessibilityContrast.self].rawValue != current[UITraitAccessibilityContrast.self].rawValue
    case ObjectIdentifier(UITraitSceneCaptureState.self):
        return previous[UITraitSceneCaptureState.self].rawValue != current[UITraitSceneCaptureState.self].rawValue
    case ObjectIdentifier(UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self):
        return previous[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self] != current[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self]
    default:
        break
    }
    // UITraitDefinition.Value is unconstrained. When comparison is impossible,
    // notify conservatively so a custom trait never silently misses an update.
    guard let value = previous[trait] as? any Equatable else { return true }
    return !equal(value, current[trait])
}

private func notifyTraitChange(on object: UITraitEnvironment, previousCollection: UITraitCollection?) {
    guard let list = objc_getAssociatedObject(object, &registrationsKey) as? RegistrationList,
          let previousCollection else { return }
    let current = object.traitCollection
    let snapshot = list.items
    for entry in snapshot {
        guard entry.traits.contains(where: { changed($0, from: previousCollection, to: current) }),
              list.items.contains(where: { $0 === entry }) else { continue }
        entry.handler(object, previousCollection)
    }
}

private let installViewSwizzle: Void = {
    let selector = #selector(UIView.traitCollectionDidChange(_:))
    guard let method = class_getInstanceMethod(UIView.self, selector) else { return }
    let originalIMP = method_getImplementation(method)
    typealias OriginalFn = @convention(c) (AnyObject, Selector, UITraitCollection?) -> Void
    let original = unsafeBitCast(originalIMP, to: OriginalFn.self)
    let block: @convention(block) (UIView, UITraitCollection?) -> Void = { view, previous in
        original(view, selector, previous)
        notifyTraitChange(on: view, previousCollection: previous)
    }
    method_setImplementation(method, imp_implementationWithBlock(block))
}()

private let installControllerSwizzle: Void = {
    let selector = #selector(UIViewController.traitCollectionDidChange(_:))
    guard let method = class_getInstanceMethod(UIViewController.self, selector) else { return }
    let originalIMP = method_getImplementation(method)
    typealias OriginalFn = @convention(c) (AnyObject, Selector, UITraitCollection?) -> Void
    let original = unsafeBitCast(originalIMP, to: OriginalFn.self)
    let block: @convention(block) (UIViewController, UITraitCollection?) -> Void = { controller, previous in
        original(controller, selector, previous)
        notifyTraitChange(on: controller, previousCollection: previous)
    }
    method_setImplementation(method, imp_implementationWithBlock(block))
}()

extension UIView {
    @discardableResult
    @MainActor
    public func registerForTraitChanges<TraitEnvironment: UITraitEnvironment>(
        _ traits: [UITrait],
        handler: @escaping (TraitEnvironment, UITraitCollection) -> Void
    ) -> any UITraitChangeRegistration {
        _ = installViewSwizzle
        let token = OmniTraitChangeRegistration()
        let entry = RegistrationEntry(token: token, traits: traits) { env, previous in
            guard let typed = env as? TraitEnvironment else { return }
            handler(typed, previous)
        }
        registrationList(for: self).items.append(entry)
        return token
    }

    @MainActor
    public func unregisterForTraitChanges(_ registration: any UITraitChangeRegistration) {
        unregister(registration, on: self)
    }
}

extension UIViewController {
    @discardableResult
    @MainActor
    public func registerForTraitChanges<TraitEnvironment: UITraitEnvironment>(
        _ traits: [UITrait],
        handler: @escaping (TraitEnvironment, UITraitCollection) -> Void
    ) -> any UITraitChangeRegistration {
        _ = installControllerSwizzle
        let token = OmniTraitChangeRegistration()
        let entry = RegistrationEntry(token: token, traits: traits) { env, previous in
            guard let typed = env as? TraitEnvironment else { return }
            handler(typed, previous)
        }
        registrationList(for: self).items.append(entry)
        return token
    }

    @MainActor
    public func unregisterForTraitChanges(_ registration: any UITraitChangeRegistration) {
        unregister(registration, on: self)
    }
}

extension UIWindowScene {
    @discardableResult
    @MainActor
    public func registerForTraitChanges<TraitEnvironment: UITraitEnvironment>(
        _ traits: [UITrait],
        handler: @escaping (TraitEnvironment, UITraitCollection) -> Void
    ) -> any UITraitChangeRegistration {
        let token = OmniTraitChangeRegistration()
        let entry = RegistrationEntry(token: token, traits: traits) { env, previous in
            guard let typed = env as? TraitEnvironment else { return }
            handler(typed, previous)
        }
        registrationList(for: self).items.append(entry)
        return token
    }

    @MainActor
    public func unregisterForTraitChanges(_ registration: any UITraitChangeRegistration) {
        unregister(registration, on: self)
    }
}
