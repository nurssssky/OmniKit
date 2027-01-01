import UIKit
#if !OMNIKIT_LAYOUT_DIRECTION_HOST
import DeveloperToolsSupport
#endif

private struct AccentScaleTrait: UITraitDefinition {
    static let defaultValue: CGFloat = 1.0
}

private struct FeatureFlagTrait: UITraitDefinition {
    static let defaultValue: Bool = false
}

private final class RegistrationCaptureProbe: NSObject {
    var calls = 0
    func observe() { calls += 1 }
}

#if !OMNIKIT_LAYOUT_DIRECTION_HOST
private struct OptionalWidthTrait: UITraitDefinition {
    static let defaultValue: CGFloat? = 44
}
#endif

@main
@MainActor
struct UIKitClient {
    static func verifyLayoutDirectionOverrides() {
        let content = UIView()
        precondition(content.semanticContentAttribute == .unspecified)
        content.traitOverrides.layoutDirection = .rightToLeft
        precondition(content.semanticContentAttribute == .forceRightToLeft)
        precondition(content.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        content.traitOverrides[AccentScaleTrait.self] = 3
        precondition(content.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        content.traitOverrides.layoutDirection = .leftToRight
        precondition(content.semanticContentAttribute == .forceLeftToRight)
        precondition(content.effectiveUserInterfaceLayoutDirection == .leftToRight)
        content.traitOverrides.remove(UITraitLayoutDirection.self)
        precondition(content.semanticContentAttribute == .unspecified)
        precondition(!content.traitOverrides.contains(UITraitLayoutDirection.self))

        // Explicit widget and direction semantics must remain authoritative.
        for semantic in [UISemanticContentAttribute.playback, .spatial, .forceLeftToRight, .forceRightToLeft] {
            let widget = UIView()
            widget.semanticContentAttribute = semantic
            widget.traitOverrides.layoutDirection = .rightToLeft
            precondition(widget.semanticContentAttribute == semantic)
            widget.traitOverrides.layoutDirection = .leftToRight
            precondition(widget.semanticContentAttribute == semantic)
            widget.traitOverrides.remove(UITraitLayoutDirection.self)
            precondition(widget.semanticContentAttribute == semantic)
        }

        // A caller can reclaim the property after the adapter sets it. An
        // unrelated trait edit or later clearing must not undo their setting.
        content.traitOverrides.layoutDirection = .rightToLeft
        content.semanticContentAttribute = .spatial
        content.traitOverrides[FeatureFlagTrait.self] = true
        precondition(content.semanticContentAttribute == .spatial)
        content.traitOverrides.remove(UITraitLayoutDirection.self)
        precondition(content.semanticContentAttribute == .spatial)

        content.semanticContentAttribute = .unspecified
        content.traitOverrides.layoutDirection = .rightToLeft
        content.semanticContentAttribute = .unspecified
        content.traitOverrides[AccentScaleTrait.self] = 4
        precondition(content.semanticContentAttribute == .unspecified)
        content.traitOverrides.remove(UITraitLayoutDirection.self)
        precondition(content.semanticContentAttribute == .unspecified)

        // Setting the unspecified trait value also releases our forcing.
        content.traitOverrides.layoutDirection = .rightToLeft
        content.traitOverrides.layoutDirection = .unspecified
        precondition(content.semanticContentAttribute == .unspecified)

        // A direction edit must leave the existing native style bridge intact.
        content.overrideUserInterfaceStyle = .light
        content.traitOverrides.userInterfaceStyle = .dark
        content.traitOverrides.layoutDirection = .rightToLeft
        precondition(content.overrideUserInterfaceStyle == .dark)
        content.traitOverrides.remove(UITraitUserInterfaceStyle.self)
        precondition(content.overrideUserInterfaceStyle == .light)
        precondition(content.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        content.traitOverrides.remove(UITraitLayoutDirection.self)
        precondition(content.semanticContentAttribute == .unspecified)
        print("UIKIT_LAYOUT_DIRECTION_PASS rtl=applied ltr=applied explicit=preserved restored=unspecified")
    }

    static func verifyPopoverGeometry() {
        // Both views are in the same owned UIWindow, as required by the
        // public iOS 16 UIView rectangle conversion. Their nonzero offsets
        // distinguish reference-local from window or owning-view coordinates.
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        let reference = UIView(frame: CGRect(x: 40, y: 60, width: 300, height: 260))
        let owner = UIView(frame: CGRect(x: 25, y: 35, width: 160, height: 140))
        window.addSubview(reference)
        reference.addSubview(owner)

        let guide = UILayoutGuide()
        owner.addLayoutGuide(guide)
        // Absolute left/top constraints make the expected geometry independent
        // of the current language direction. Force a real legacy layout before
        // reading the guide's documented owning-view-local layoutFrame.
        NSLayoutConstraint.activate([
            guide.leftAnchor.constraint(equalTo: owner.leftAnchor, constant: 14),
            guide.topAnchor.constraint(equalTo: owner.topAnchor, constant: 20),
            guide.widthAnchor.constraint(equalToConstant: 50),
            guide.heightAnchor.constraint(equalToConstant: 35),
        ])
        owner.setNeedsLayout()
        owner.layoutIfNeeded()
        precondition(guide.owningView === owner && owner.window === window && reference.window === window)
        let guideLocal = CGRect(x: 14, y: 20, width: 50, height: 35)
        let guideExpected = CGRect(x: 39, y: 55, width: 50, height: 35)
        precondition(guide.layoutFrame == guideLocal)
        precondition(owner.convert(guideLocal, to: reference) == guideExpected)
        let guideSource: any UIPopoverPresentationControllerSourceItem = guide
        precondition(guideSource.frame(in: reference) == guideExpected)

        // UIKit documents frame as undefined with a nonidentity transform.
        // Set bounds and center instead, then scale about the bounds center.
        // A nonzero bounds origin detects an incorrect use of a zero-origin
        // or already-superview-local rectangle in place of actual bounds.
        let transformed = UIView()
        owner.addSubview(transformed)
        transformed.bounds = CGRect(x: 7, y: 11, width: 30, height: 20)
        transformed.center = CGPoint(x: 90, y: 70)
        transformed.transform = CGAffineTransform(scaleX: 2, y: 3)
        precondition(transformed.window === window)
        let transformedExpected = CGRect(x: 85, y: 75, width: 60, height: 60)
        precondition(transformed.convert(transformed.bounds, to: reference) == transformedExpected)
        let viewSource: any UIPopoverPresentationControllerSourceItem = transformed
        precondition(viewSource.frame(in: reference) == transformedExpected)
        withExtendedLifetime(window) {}
        print("POPOVER_GEOMETRY_PASS guide=39,55,50,35 transformed=85,75,60,60 sameWindow=ok")
    }

    static func verifyTraitRegistrationLifetime() {
        // Two independent registrations on the same owner. Keep both opaque
        // tokens alive beyond explicit cancellation, but never capture the
        // observed view itself in the closures.
        let view = UIView()
        weak var firstCapture: RegistrationCaptureProbe?
        weak var secondCapture: RegistrationCaptureProbe?
        // Let the compiler infer the opaque protocol's type from the real
        // import. The legacy bridge does not expose a named token type here.
        let retained = autoreleasepool {
            let first = RegistrationCaptureProbe()
            let second = RegistrationCaptureProbe()
            firstCapture = first
            secondCapture = second
            let firstToken = view.registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
                (_: UIView, _: UITraitCollection) in first.observe()
            }
            let secondToken = view.registerForTraitChanges([UITraitHorizontalSizeClass.self]) {
                (_: UIView, _: UITraitCollection) in second.observe()
            }
            return (firstToken, secondToken)
        }
        precondition(firstCapture != nil && secondCapture != nil)
        autoreleasepool { view.unregisterForTraitChanges(retained.0) }
        precondition(firstCapture == nil && secondCapture != nil)
        autoreleasepool { view.unregisterForTraitChanges(retained.1) }
        precondition(secondCapture == nil)
        withExtendedLifetime(retained) {}

        // Destruction of the observed object also removes registrations even
        // if its caller kept the token. No closure holds the owner itself.
        weak var destroyedOwner: UIView?
        weak var destroyedCapture: RegistrationCaptureProbe?
        let retainedAfterOwner = autoreleasepool {
            let owner = UIView()
            let capture = RegistrationCaptureProbe()
            destroyedOwner = owner
            destroyedCapture = capture
            let token = owner.registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
                (_: UIView, _: UITraitCollection) in capture.observe()
            }
            precondition(destroyedCapture != nil)
            withExtendedLifetime(owner) {}
            return token
        }
        precondition(destroyedOwner == nil && destroyedCapture == nil)
        withExtendedLifetime(retainedAfterOwner) {}
        print("UIKIT_TRAIT_TOKEN_LIFETIME_PASS unregister=released independent=preserved owner=released token=retained")
    }

#if OMNIKIT_LAYOUT_DIRECTION_HOST
    static func main() {
        verifyLayoutDirectionOverrides()
        verifyPopoverGeometry()
        verifyTraitRegistrationLifetime()
    }
#else
    static func verifyAccessibility() {
        let category = UIAccessibilityCustomAction.editCategory
        let change = UIAccessibilityCustomAction(name: "Modify") { _ in true }
        let other = UIAccessibilityCustomAction(name: "Other") { _ in false }
        precondition(!category.isEmpty && change.category == nil)
        change.category = category
        precondition(change.category == category && other.category == nil)
        change.category = nil
        precondition(change.category == nil)
        let key = NSAttributedString.Key.accessibilitySpeechAnnouncementPriority
        let priorities: [UIAccessibilityPriority] = [.high, .default, .low]
        precondition(Set(priorities.map(\.rawValue)).count == 3)
        for value in priorities {
            let message = NSAttributedString(string: "Saved", attributes: [key: value.rawValue])
            precondition(message.attribute(key, at: 0, effectiveRange: nil) as? String == value.rawValue)
        }
        precondition(UIAccessibilityTraits.toggleButton == .button)
        precondition(!UIAccessibilityTraits.toggleButton.contains(.selected))
        print("UIKIT_ACCESSIBILITY_PASS toggle=button categories=isolated priorities=3")
    }

    static func verifyUpdateLinkLifetime(view: UIView) {
        weak var active: UIUpdateLink?
        weak var stopped: UIUpdateLink?
        autoreleasepool {
            let first = UIUpdateLink(view: view)
            let second = UIUpdateLink(view: view)
            precondition(first.isEnabled && second.isEnabled)
            first.isEnabled = true
            second.isEnabled = true
            second.isEnabled = false
            second.isEnabled = true
            second.isEnabled = false
            precondition(first.isEnabled && !second.isEnabled)
            active = first
            stopped = second
        }
        precondition(active == nil && stopped == nil)
        print("UIKIT_UPDATE_DEFAULT_PASS enabled=true")
        print("UIKIT_UPDATE_LIFETIME_PASS active=released stopped=released")
    }

    static func verifyActionOwnership() {
        weak var captured: NSObject?
        weak var unselected: UIImage?
        autoreleasepool {
            let token = NSObject()
            let image = UIImage()
            captured = token
            unselected = image
            let action = UIAction(title: "Lifetime", image: image, selectedImage: UIImage(), state: .on) { _ in
                withExtendedLifetime(token) {}
            }
            precondition(action.image !== image)
        }
        precondition(captured == nil && unselected == nil)
        print("UIKIT_ACTION_LIFETIME_PASS capture=released image=released")
    }

    static func verifyResources() throws {
        let manager = FileManager.default
        let url = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        try manager.createDirectory(at: url, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: url) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 7, height: 3)
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let png = renderer.pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        try png.write(to: url.appendingPathComponent("OmniIcon.png"))
        guard let bundle = Bundle(url: url) else { preconditionFailure("missing fixture bundle") }
        let icon = ImageResource(name: "OmniIcon", bundle: bundle)
        let image = UIImage(resource: icon)
        precondition(image.size == size && image.cgImage?.width == 7)
        let missing = ImageResource(name: "OmniIcon", bundle: .main)
        precondition(UIImage(resource: missing).size == .zero)
        let absent = ColorResource(name: "NoSuchColor", bundle: bundle)
        precondition(UIColor(resource: absent) == .clear)
        print("UIKIT_RESOURCES_PASS bundle=7x3 missingImage=empty missingColor=clear")
    }

    static func main() throws {
        try verifyResources()
        verifyActionOwnership()
        verifyAccessibility()
        verifyLayoutDirectionOverrides()
        verifyPopoverGeometry()
        verifyTraitRegistrationLifetime()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        let child = UIView(frame: CGRect(x: 20, y: 40, width: 80, height: 50))
        let orphan = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        let guide = UILayoutGuide()
        root.addSubview(child)
        root.addLayoutGuide(guide)
        window.addSubview(root)

        let childSource: any UIPopoverPresentationControllerSourceItem = child
        let selfSource: any UIPopoverPresentationControllerSourceItem = root
        let orphanSource: any UIPopoverPresentationControllerSourceItem = orphan
        let customButton = UIBarButtonItem(customView: child)
        let customSource: any UIPopoverPresentationControllerSourceItem = customButton
        let bareButton = UIBarButtonItem(title: "Test", style: .plain, target: nil, action: nil)
        let bareSource: any UIPopoverPresentationControllerSourceItem = bareButton

        precondition(childSource.frame(in: root) == CGRect(x: 20, y: 40, width: 80, height: 50))
        precondition(selfSource.frame(in: root) == CGRect(x: 0, y: 0, width: 300, height: 300))
        precondition(orphanSource.frame(in: root) == nil)
        precondition(customSource.frame(in: root) == CGRect(x: 20, y: 40, width: 80, height: 50))
        precondition(bareSource.frame(in: root) == nil)
        let guideSource: any UIPopoverPresentationControllerSourceItem = guide
        precondition(guideSource.frame(in: root) == .zero)
        print("POPOVER_FRAME_PASS child=20,40,80,50 self=bounds orphan=nil barCustom=ok barBare=nil")

        var animated = false
        var completed = false
        UIView.animate(springDuration: 0.0, bounce: 0.25, initialSpringVelocity: 0.0, delay: 0.0, options: []) {
            child.alpha = 0.5
            animated = true
        } completion: { _ in
            completed = true
        }
        precondition(animated && child.alpha == 0.5)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        var negativeBounceAnimated = false
        UIView.animate(springDuration: 0.0, bounce: -0.5, initialSpringVelocity: 0.0, delay: 0.0, options: []) {
            child.alpha = 1.0
            negativeBounceAnimated = true
        } completion: { _ in }
        precondition(negativeBounceAnimated && child.alpha == 1.0)
        print("SPRING_ANIMATE_PASS alpha=0.5->1.0 completed=\(completed)")

        let base = UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceStyle: .light),
            UITraitCollection(displayScale: 2.0),
        ])
        precondition(base[UITraitUserInterfaceStyle.self] == .light)
        precondition(base[UITraitDisplayScale.self] == 2.0)
        precondition(base[AccentScaleTrait.self] == 1.0)
        let hiddenWidth = base.modifyingTraits { $0[OptionalWidthTrait.self] = nil }
        precondition(base[OptionalWidthTrait.self] == 44 && hiddenWidth[OptionalWidthTrait.self] == nil)
        precondition(base[FeatureFlagTrait.self] == false)

        let modified = base.modifyingTraits { traits in
            traits.userInterfaceStyle = .dark
            traits.horizontalSizeClass = .compact
            traits.verticalSizeClass = .regular
            traits.layoutDirection = .rightToLeft
            traits.preferredContentSizeCategory = .accessibilityLarge
            traits.legibilityWeight = .bold
            traits.activeAppearance = .active
            traits.accessibilityContrast = .high
            traits.sceneCaptureState = .active
            traits[AccentScaleTrait.self] = 2.5
            traits[FeatureFlagTrait.self] = true
        }
        precondition(modified[UITraitUserInterfaceStyle.self] == .dark)
        precondition(modified[UITraitHorizontalSizeClass.self] == .compact)
        precondition(modified[UITraitVerticalSizeClass.self] == .regular)
        precondition(modified[UITraitLayoutDirection.self] == .rightToLeft)
        precondition(modified[UITraitPreferredContentSizeCategory.self] == .accessibilityLarge)
        precondition(modified[UITraitLegibilityWeight.self] == .bold)
        precondition(modified[UITraitActiveAppearance.self] == .active)
        precondition(modified[UITraitAccessibilityContrast.self] == .high)
        precondition(modified[AccentScaleTrait.self] == 2.5)
        precondition(modified[FeatureFlagTrait.self] == true)
        precondition(base[AccentScaleTrait.self] == 1.0)

        let priorStyle = child.overrideUserInterfaceStyle
        child.traitOverrides.userInterfaceStyle = .dark
        child.traitOverrides[AccentScaleTrait.self] = 3.0
        precondition(child.overrideUserInterfaceStyle == .dark)
        precondition(child.traitOverrides.contains(AccentScaleTrait.self))
        precondition(child.traitOverrides[AccentScaleTrait.self] == 3.0)
        child.traitOverrides[OptionalWidthTrait.self] = nil
        precondition(child.traitOverrides.contains(OptionalWidthTrait.self))
        precondition(child.traitOverrides[OptionalWidthTrait.self] == nil)
        child.traitOverrides.remove(OptionalWidthTrait.self)
        precondition(child.traitOverrides[OptionalWidthTrait.self] == 44)
        child.traitOverrides.remove(AccentScaleTrait.self)
        precondition(!child.traitOverrides.contains(AccentScaleTrait.self))

        var fired = 0
        var customFired = 0
        let registration = child.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (_: UIView, previous: UITraitCollection) in
            fired += 1
        }
        let custom = child.registerForTraitChanges([FeatureFlagTrait.self, AccentScaleTrait.self]) {
            (_: UIView, _: UITraitCollection) in customFired += 1
        }
        child.traitCollectionDidChange(nil)
        child.traitCollectionDidChange(child.traitCollection)
        child.traitCollectionDidChange(child.traitCollection.modifyingTraits { $0.displayScale = 4 })
        precondition(fired == 0 && customFired == 0)
        let customPrevious = child.traitCollection.modifyingTraits {
            $0[FeatureFlagTrait.self] = true
            $0[AccentScaleTrait.self] = 4
        }
        child.traitCollectionDidChange(customPrevious)
        precondition(customPrevious !== child.traitCollection)
        precondition(customPrevious[AccentScaleTrait.self] == 4 && child.traitCollection[AccentScaleTrait.self] == 1)
        precondition(customPrevious[FeatureFlagTrait.self] && !child.traitCollection[FeatureFlagTrait.self])
        precondition(fired == 0 && customFired == 1)
        child.traitCollectionDidChange(base)
        precondition(fired == 1 && customFired == 1)
        child.unregisterForTraitChanges(registration)
        child.unregisterForTraitChanges(custom)
        child.traitCollectionDidChange(base)
        precondition(fired == 1)

        let controller = UIViewController()
        var vcFired = 0
        let vcRegistration = controller.registerForTraitChanges([UITraitHorizontalSizeClass.self]) {
            (_: UIViewController, _: UITraitCollection) in vcFired += 1
        }
        controller.traitCollectionDidChange(controller.traitCollection)
        precondition(vcFired == 0)
        let previousSize = controller.traitCollection.horizontalSizeClass == .compact
            ? UIUserInterfaceSizeClass.regular : .compact
        let previous = UITraitCollection(horizontalSizeClass: previousSize)
        controller.traitCollectionDidChange(previous)
        controller.unregisterForTraitChanges(vcRegistration)
        controller.traitCollectionDidChange(previous)
        precondition(vcFired == 1)
        child.traitOverrides.remove(UITraitUserInterfaceStyle.self)
        precondition(child.overrideUserInterfaceStyle == priorStyle)
        controller.overrideUserInterfaceStyle = .light
        controller.traitOverrides.userInterfaceStyle = .dark
        precondition(controller.overrideUserInterfaceStyle == .dark)
        controller.traitOverrides[FeatureFlagTrait.self] = true
        controller.traitOverrides.remove(UITraitUserInterfaceStyle.self)
        precondition(controller.overrideUserInterfaceStyle == .light && controller.traitOverrides[FeatureFlagTrait.self])
        controller.traitOverrides.userInterfaceStyle = .dark
        controller.overrideUserInterfaceStyle = .unspecified
        controller.traitOverrides.remove(UITraitUserInterfaceStyle.self)
        precondition(controller.overrideUserInterfaceStyle == .unspecified)
        print("UIKIT_TRAIT_RESTORE_PASS view=restored controller=light external=preserved")
        print("UIKIT_TRAIT_FILTER_PASS unchanged=0 unrelated=0 mixed=1 unregister=ok")
        print("UIKIT_TRAITS_PASS custom=2.5 style=dark overrides=ok viewReg=1 vcReg=1")

        let offImage = UIImage()
        let onImage = UIImage()
        let offAction = UIAction(title: "Off", subtitle: "Sub", image: offImage, selectedImage: onImage, state: .off) { _ in }
        let onAction = UIAction(title: "On", subtitle: "Sub2", image: offImage, selectedImage: onImage, state: .on) { _ in }
        precondition(offAction.title == "Off" && offAction.subtitle == "Sub" && offAction.image === offImage)
        precondition(onAction.title == "On" && onAction.subtitle == "Sub2" && onAction.image === onImage)
        print("UIACTION_PASS off=image on=selectedImage subtitle=ok")

        let textField = UITextField(frame: CGRect(x: 0, y: 0, width: 120, height: 32))
        let selectionInteraction = UITextSelectionDisplayInteraction(textInput: textField, delegate: DummySelectionDelegate())
        textField.addInteraction(selectionInteraction)
        selectionInteraction.layoutManagedSubviews()
        selectionInteraction.isActivated = false
        precondition(selectionInteraction.view === textField && !selectionInteraction.isActivated)

        let tab = UITab(title: "Home", image: offImage, identifier: "home") { _ in controller }
        tab.subtitle = "Main"
        tab.badgeValue = "3"
        precondition(tab.identifier == "home" && tab.title == "Home" && tab.subtitle == "Main" && tab.badgeValue == "3")
        precondition(tab.viewController === controller)

        let phase = UIUpdateActionPhase.beforeCADisplayLinkDispatch
        verifyUpdateLinkLifetime(view: root)
        precondition(phase === UIUpdateActionPhase.beforeCADisplayLinkDispatch)
        var updateFired = false
        let updateLink = UIUpdateLink(view: root)
        updateLink.addAction(to: phase) { _, info in
            if info.modelTime > 0 { updateFired = true }
        }
        updateLink.isEnabled = true
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        updateLink.isEnabled = false
        precondition(updateLink.currentUpdateInfo() == nil)
        print("UIKIT_OBJC_CLASSES_PASS selection=ok tab=home updatePhase=ok updateFired=\(updateFired)")
    }
#endif
}

#if !OMNIKIT_LAYOUT_DIRECTION_HOST
private final class DummySelectionDelegate: NSObject, UITextSelectionDisplayInteractionDelegate {}
#endif
