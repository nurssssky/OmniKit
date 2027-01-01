import UIKit
import Foundation
import Darwin

private func step(_ message: String) {
    print("TRAIT_DIAG_STEP \(message)")
    fflush(stdout)
}

private func require(_ condition: Bool, _ label: String) {
    if !condition {
        print("TRAIT_DIAG_FAIL check=\(label)")
        fflush(stdout)
        exit(65)
    }
    step("check=\(label) result=ok")
}


@inline(never)
private func compareErased<T: Equatable>(_ first: T, _ second: Any) -> Bool? {
    guard let typed = second as? T else { return nil }
    return first == typed
}

@inline(never)
private func traceAny(_ left: Any, _ right: Any, traitName: String, label: String) {
    let equatable = left as? any Equatable
    let outcome = equatable.flatMap { compareErased($0, right) }
    let equalText = outcome.map { String($0) } ?? "unavailable"
    step("compare=\(label) trait=\(traitName) type=\(String(reflecting: type(of: left))) equatable=\(equatable != nil) equal=\(equalText)")
}

@inline(never)
private func tracePair(_ previous: UITraitCollection, _ current: UITraitCollection, label: String) {
    let leftStyle = previous.userInterfaceStyle.rawValue
    let rightStyle = current.userInterfaceStyle.rawValue
    let leftSize = previous.horizontalSizeClass.rawValue
    let rightSize = current.horizontalSizeClass.rawValue
    step("pair=\(label) sameCollection=\(previous === current) nativeStyle=\(leftStyle)->\(rightStyle) nativeSize=\(leftSize)->\(rightSize)")
    traceAny(previous[UITraitUserInterfaceStyle.self], current[UITraitUserInterfaceStyle.self], traitName: "UserInterfaceStyle", label: label)
    traceAny(previous[UITraitHorizontalSizeClass.self], current[UITraitHorizontalSizeClass.self], traitName: "HorizontalSizeClass", label: label)
}

// Own detached UIView subclass, no UIWindow or scene. Returning supplied
// actual native collections and explicitly driving the public callback tests
// only the existing adapter dispatch/filtering, not automatic OS delivery.
@MainActor
private final class DiagnosticTraitView: UIView {
    var supplied: UITraitCollection?
    var traceGetter = false

    override var traitCollection: UITraitCollection {
        if traceGetter { step("getter traitCollection enter supplied=\(supplied != nil)") }
        let collection = supplied ?? super.traitCollection
        if traceGetter { step("getter traitCollection return native-style=\(collection.userInterfaceStyle.rawValue) native-size=\(collection.horizontalSizeClass.rawValue)") }
        return collection
    }

    func deliver(previous: UITraitCollection?, current: UITraitCollection, label: String) {
        step("delivery=\(label) before-supply")
        supplied = current
        traceGetter = true
        step("delivery=\(label) before-super-callback")
        super.traitCollectionDidChange(previous)
        step("delivery=\(label) after-super-callback")
        traceGetter = false
    }
}

@MainActor
private func makeTraits(_ style: UIUserInterfaceStyle, _ horizontal: UIUserInterfaceSizeClass, label: String) -> UITraitCollection {
    step("key=\(label).style before-constructor")
    let styleOnly = UITraitCollection(userInterfaceStyle: style)
    step("key=\(label).style after-constructor")
    let actualStyle = styleOnly.userInterfaceStyle
    step("key=\(label).style native-read=\(actualStyle.rawValue)")
    require(actualStyle == style, "\(label).style.native")
    step("key=\(label).size before-constructor")
    let sizeOnly = UITraitCollection(horizontalSizeClass: horizontal)
    step("key=\(label).size after-constructor")
    let actualSize = sizeOnly.horizontalSizeClass
    step("key=\(label).size native-read=\(actualSize.rawValue)")
    require(actualSize == horizontal, "\(label).size.native")
    step("key=\(label).merge before-constructor")
    let merged = UITraitCollection(traitsFrom: [styleOnly, sizeOnly])
    step("key=\(label).merge after-constructor")
    let mergedStyle = merged.userInterfaceStyle
    let mergedSize = merged.horizontalSizeClass
    step("key=\(label).merged native-style=\(mergedStyle.rawValue) native-size=\(mergedSize.rawValue)")
    require(mergedStyle == style && mergedSize == horizontal, "\(label).merge.native")
    step("key=\(label).style before-owned-subscript")
    let ownedStyle = merged[UITraitUserInterfaceStyle.self]
    step("key=\(label).style after-owned-subscript value=\(ownedStyle.rawValue)")
    require(ownedStyle == style, "\(label).style.owned")
    step("key=\(label).size before-owned-subscript")
    let ownedSize = merged[UITraitHorizontalSizeClass.self]
    step("key=\(label).size after-owned-subscript value=\(ownedSize.rawValue)")
    require(ownedSize == horizontal, "\(label).size.owned")
    return merged
}

@main
@MainActor
struct TraitsFilterDifferential {
    static func main() {
        setbuf(stdout, nil)
        guard CommandLine.arguments.count == 2 else { exit(64) }
        let mode = CommandLine.arguments[1]
        guard ["keys", "control", "style", "size", "nil", "sequence"].contains(mode) else { exit(64) }
        print("OWNED_TRAIT_FILTER_DIFF_ENTRY mode=\(mode)")
        require(Thread.isMainThread, "main-thread")
        let lightCompact = makeTraits(.light, .compact, label: "lightCompact")
        let darkCompact = makeTraits(.dark, .compact, label: "darkCompact")
        let darkRegular = makeTraits(.dark, .regular, label: "darkRegular")
        print("UIKIT_TRAIT_DIAG_KEYS_PASS native=3 style+size=owned-subscript")
        if mode == "keys" {
            print("OWNED_TRAIT_FILTER_DIFF_PASS mode=\(mode)")
            return
        }
        step("owner before-construction")
        let owner = DiagnosticTraitView()
        step("owner after-construction")
        require(owner.window == nil, "owner.detached")
        owner.supplied = lightCompact
        step("owner before-current-read")
        require(owner.traitCollection === lightCompact, "owner.current-supplied")
        step("owner after-current-read")
        if mode == "control" {
            // No provider registration or swizzle was installed in this mode.
            // A failure here means the synthetic superclass callback context
            // is not supported independently of the provider filter.
            owner.deliver(previous: lightCompact, current: darkCompact, label: "control-style")
            print("UIKIT_TRAIT_DIAG_CONTROL_PASS detached-super-callback=returned registration=none")
            print("OWNED_TRAIT_FILTER_DIFF_PASS mode=\(mode)")
            return
        }
        let ownerID = ObjectIdentifier(owner)
        var expectedPrevious: UITraitCollection?
        var styles = 0, sizes = 0, either = 0, empty = 0, wrong = 0
        func verifyEvent(_ view: UIView, _ previous: UITraitCollection, _ label: String) {
            step("handler=\(label) entered")
            require(ObjectIdentifier(view) == ownerID, "handler.\(label).owner")
            require(previous === expectedPrevious, "handler.\(label).previous")
            tracePair(previous, view.traitCollection, label: "handler.\(label)")
        }
        step("registration=style before")
        let styleToken = owner.registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
            (view: DiagnosticTraitView, previous: UITraitCollection) in
            verifyEvent(view, previous, "style")
            styles += 1
            step("handler=style count=\(styles)")
        }
        step("registration=style after")
        defer { owner.unregisterForTraitChanges(styleToken) }
        step("registration=size before")
        let sizeToken = owner.registerForTraitChanges([UITraitHorizontalSizeClass.self]) {
            (view: DiagnosticTraitView, previous: UITraitCollection) in
            verifyEvent(view, previous, "size")
            sizes += 1
            step("handler=size count=\(sizes)")
        }
        step("registration=size after")
        defer { owner.unregisterForTraitChanges(sizeToken) }
        func deliver(_ previous: UITraitCollection?, _ current: UITraitCollection, _ label: String) {
            expectedPrevious = previous
            if let previous { tracePair(previous, current, label: "before.\(label)") }
            owner.deliver(previous: previous, current: current, label: label)
            if let previous { tracePair(previous, owner.traitCollection, label: "after.\(label)") }
            step("delivery=\(label) counts style=\(styles) size=\(sizes) either=\(either) empty=\(empty) wrong=\(wrong)")
        }
        if mode == "style" {
            deliver(lightCompact, darkCompact, "style-only")
            require(styles == 1 && sizes == 0, "style-only.filter")
            print("UIKIT_TRAIT_DIAG_STYLE_PASS style=1 size=0 context=controlled-detached")
        } else if mode == "size" {
            owner.supplied = darkCompact
            deliver(darkCompact, darkRegular, "size-only")
            require(styles == 0 && sizes == 1, "size-only.filter")
            print("UIKIT_TRAIT_DIAG_SIZE_PASS style=0 size=1 context=controlled-detached")
        } else if mode == "nil" {
            deliver(nil, lightCompact, "nil-previous")
            require(styles == 0 && sizes == 0, "nil-previous.filter")
            print("UIKIT_TRAIT_DIAG_NIL_PASS style=0 size=0 context=controlled-detached")
        } else {
            step("registration=either before")
            let eitherToken = owner.registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitHorizontalSizeClass.self]) {
                (view: DiagnosticTraitView, previous: UITraitCollection) in
                verifyEvent(view, previous, "either")
                either += 1
                step("handler=either count=\(either)")
            }
            step("registration=either after")
            defer { owner.unregisterForTraitChanges(eitherToken) }
            step("registration=empty before")
            let emptyToken = owner.registerForTraitChanges([]) {
                (_: UIView, _: UITraitCollection) in empty += 1; step("handler=empty unexpected")
            }
            step("registration=empty after")
            defer { owner.unregisterForTraitChanges(emptyToken) }
            step("registration=wrong before")
            let wrongToken = owner.registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
                (_: UIViewController, _: UITraitCollection) in wrong += 1; step("handler=wrong unexpected")
            }
            step("registration=wrong after")
            defer { owner.unregisterForTraitChanges(wrongToken) }
            // First exercise concrete previous values; nil is separately
            // isolated as it may not be a valid manually driven UIKit event.
            deliver(lightCompact, lightCompact, "unchanged")
            require(styles == 0 && sizes == 0 && either == 0 && empty == 0 && wrong == 0, "unchanged.filter")
            deliver(lightCompact, darkCompact, "style-only")
            require(styles == 1 && sizes == 0 && either == 1, "style-only.filter")
            deliver(darkCompact, darkRegular, "size-only")
            require(styles == 1 && sizes == 1 && either == 2, "size-only.filter")
            deliver(darkRegular, lightCompact, "both")
            require(styles == 2 && sizes == 2 && either == 3 && empty == 0 && wrong == 0, "both.filter")
            step("unregister=style before")
            owner.unregisterForTraitChanges(styleToken)
            step("unregister=style after")
            deliver(lightCompact, darkCompact, "after-unregister")
            require(styles == 2 && sizes == 2 && either == 4 && empty == 0 && wrong == 0, "unregister.filter")
            print("UIKIT_TRAIT_DIAG_SEQUENCE_PASS style=2 size=2 combined=4 unchanged=quiet unregister=quiet environment=typed previous=preserved context=controlled-detached")
        }
        print("OWNED_TRAIT_FILTER_DIFF_PASS mode=\(mode)")
    }
}
