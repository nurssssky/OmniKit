import UIKit
import Foundation
import Darwin

private func step(_ message: String) {
    print("TRAIT_MATRIX_STEP \(message)")
    fflush(stdout)
}
private func require(_ condition: Bool, _ label: String) {
    guard condition else {
        print("TRAIT_MATRIX_FAIL check=\(label)")
        fflush(stdout)
        exit(65)
    }
    step("check=\(label) result=ok")
}
private struct MatrixEquatableTrait: UITraitDefinition {
    static let defaultValue = false
}
private struct MatrixOpaqueValue { let number: Int }
private struct MatrixOpaqueTrait: UITraitDefinition {
    static let defaultValue = MatrixOpaqueValue(number: 7)
}

@MainActor
private final class MatrixView: UIView {
    var supplied: UITraitCollection?
    override var traitCollection: UITraitCollection { supplied ?? super.traitCollection }
    func deliver(_ previous: UITraitCollection, _ current: UITraitCollection) {
        supplied = current
        super.traitCollectionDidChange(previous)
    }
}

@main
@MainActor
struct TraitComparatorMatrix {
    static func main() {
        setbuf(stdout, nil)
        print("OWNED_TRAIT_COMPARATOR_MATRIX_ENTRY")
        require(Thread.isMainThread, "main-thread")
        let nativeBefore = UITraitCollection(traitsFrom: [
            UITraitCollection(displayScale: 1),
            UITraitCollection(layoutDirection: .leftToRight),
            UITraitCollection(verticalSizeClass: .compact),
            UITraitCollection(horizontalSizeClass: .compact),
            UITraitCollection(userInterfaceStyle: .light),
            UITraitCollection(preferredContentSizeCategory: .medium),
            UITraitCollection(activeAppearance: .active),
            UITraitCollection(legibilityWeight: .regular),
            UITraitCollection(accessibilityContrast: .normal),
        ])
        let nativeAfter = UITraitCollection(traitsFrom: [
            UITraitCollection(displayScale: 2),
            UITraitCollection(layoutDirection: .rightToLeft),
            UITraitCollection(verticalSizeClass: .regular),
            UITraitCollection(horizontalSizeClass: .regular),
            UITraitCollection(userInterfaceStyle: .dark),
            UITraitCollection(preferredContentSizeCategory: .large),
            // UIKit documents that active appearance is always active on iOS.
            UITraitCollection(activeAppearance: .active),
            UITraitCollection(legibilityWeight: .bold),
            UITraitCollection(accessibilityContrast: .high),
        ])
        let before = nativeBefore.modifyingTraits { overrides in
            overrides[MatrixEquatableTrait.self] = false
            overrides[MatrixOpaqueTrait.self] = MatrixOpaqueValue(number: 7)
            overrides.sceneCaptureState = .inactive
        }
        let after = nativeAfter.modifyingTraits { overrides in
            overrides[MatrixEquatableTrait.self] = true
            overrides[MatrixOpaqueTrait.self] = MatrixOpaqueValue(number: 7)
            overrides.sceneCaptureState = .active
        }
        require(before !== after, "distinct-native-collections")
        require(before[UITraitDisplayScale.self] == 1 && after[UITraitDisplayScale.self] == 2, "scale")
        require(before[UITraitLayoutDirection.self].rawValue == UITraitEnvironmentLayoutDirection.leftToRight.rawValue && after[UITraitLayoutDirection.self].rawValue == UITraitEnvironmentLayoutDirection.rightToLeft.rawValue, "layout-direction")
        require(before[UITraitVerticalSizeClass.self].rawValue == 1 && after[UITraitVerticalSizeClass.self].rawValue == 2, "vertical-size")
        require(before[UITraitHorizontalSizeClass.self].rawValue == 1 && after[UITraitHorizontalSizeClass.self].rawValue == 2, "horizontal-size")
        require(before[UITraitUserInterfaceStyle.self].rawValue == 1 && after[UITraitUserInterfaceStyle.self].rawValue == 2, "style")
        require(before[UITraitPreferredContentSizeCategory.self].rawValue == UIContentSizeCategory.medium.rawValue && after[UITraitPreferredContentSizeCategory.self].rawValue == UIContentSizeCategory.large.rawValue, "content-size")
        require(before[UITraitActiveAppearance.self].rawValue == UIUserInterfaceActiveAppearance.active.rawValue && after[UITraitActiveAppearance.self].rawValue == UIUserInterfaceActiveAppearance.active.rawValue, "active-appearance-constant")
        require(before[UITraitLegibilityWeight.self].rawValue == UILegibilityWeight.regular.rawValue && after[UITraitLegibilityWeight.self].rawValue == UILegibilityWeight.bold.rawValue, "legibility")
        require(before[UITraitAccessibilityContrast.self].rawValue == UIAccessibilityContrast.normal.rawValue && after[UITraitAccessibilityContrast.self].rawValue == UIAccessibilityContrast.high.rawValue, "contrast")
        require(before[UITraitSceneCaptureState.self].rawValue == 0 && after[UITraitSceneCaptureState.self].rawValue == 1, "owned-scene-capture-value")
        require(!before[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self] && !after[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self], "owned-default-bool")
        require(!before[MatrixEquatableTrait.self] && after[MatrixEquatableTrait.self], "custom-equatable-value")
        require(before[MatrixOpaqueTrait.self].number == 7 && after[MatrixOpaqueTrait.self].number == 7, "custom-opaque-value")
        let traits: [(String, UITrait, Bool)] = [
            ("scale", UITraitDisplayScale.self, true),
            ("layout", UITraitLayoutDirection.self, true),
            ("vertical", UITraitVerticalSizeClass.self, true),
            ("horizontal", UITraitHorizontalSizeClass.self, true),
            ("style", UITraitUserInterfaceStyle.self, true),
            ("content", UITraitPreferredContentSizeCategory.self, true),
            ("active", UITraitActiveAppearance.self, false),
            ("legibility", UITraitLegibilityWeight.self, true),
            ("contrast", UITraitAccessibilityContrast.self, true),
            ("owned-capture-state", UITraitSceneCaptureState.self, true),
            ("owned-default-bool", UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self, false),
            ("custom-equatable", MatrixEquatableTrait.self, true),
            ("custom-opaque", MatrixOpaqueTrait.self, true),
        ]
        let owner = MatrixView()
        require(owner.window == nil, "detached")
        owner.supplied = before
        let ownerID = ObjectIdentifier(owner)
        var expectedPrevious = before
        var counts = Array(repeating: 0, count: traits.count)
        let tokens = traits.enumerated().map { index, item in
            owner.registerForTraitChanges([item.1]) { (view: MatrixView, previous: UITraitCollection) in
                require(ObjectIdentifier(view) == ownerID && previous === expectedPrevious, "callback-identity.\(item.0)")
                counts[index] += 1
                step("callback=\(item.0) count=\(counts[index])")
            }
        }
        defer { for token in tokens { owner.unregisterForTraitChanges(token) } }
        step("delivery=same-before before")
        owner.deliver(before, before)
        step("delivery=same-before after counts=\(counts)")
        let stable = traits.map { $0.0 == "custom-opaque" ? 1 : 0 }
        require(counts == stable, "stable-builtins-and-equatable-quiet-opaque-notified")
        step("delivery=changed before")
        owner.deliver(before, after)
        step("delivery=changed after counts=\(counts)")
        let changed = zip(stable, traits).map { $0.0 + ($0.1.2 ? 1 : 0) }
        require(counts == changed, "changed-builtins-equatable-notified-active-default-quiet")
        expectedPrevious = after
        step("delivery=same-after before")
        owner.deliver(after, after)
        step("delivery=same-after after counts=\(counts)")
        var expected = changed
        expected[expected.count - 1] += 1
        require(counts == expected, "stable-again-opaque-conservative")
        print("UIKIT_TRAIT_COMPARATOR_MATRIX_PASS known=11 active-default=quiet customEquatable=filtered customOpaque=conservative context=controlled-detached")
        print("OWNED_TRAIT_COMPARATOR_MATRIX_PASS")
    }
}
