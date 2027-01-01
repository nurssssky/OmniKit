import SwiftUI

// Direct-source owned fixture; compile with the actual helper and native
// SwiftUI Binding. Not part of SwiftUIClient's @main or the device harness.
@main
struct NavigationItemBindingSDKFixture {
    @MainActor static func main() {
        var selected: Int? = 7
        var writes: [(Int?, Transaction)] = []
        let source = Binding<Int?>(get: { selected }, set: { value, transaction in
            selected = value
            writes.append((value, transaction))
        })
        let presented = navigationItemPresentationBinding(source)
        var dismissal = Transaction(animation: .linear(duration: 0.125))
        dismissal.disablesAnimations = true
        dismissal.isContinuous = true
        precondition(presented.wrappedValue)
        presented.transaction(dismissal).wrappedValue = true
        precondition(selected == 7 && writes.isEmpty)
        selected = 8
        precondition(presented.wrappedValue)
        presented.transaction(dismissal).wrappedValue = false
        precondition(selected == nil && writes.count == 1 && writes[0].0 == nil)
        precondition(writes[0].1.animation == dismissal.animation && writes[0].1.disablesAnimations && writes[0].1.isContinuous)
        presented.transaction(dismissal).wrappedValue = false
        presented.transaction(dismissal).wrappedValue = true
        precondition(selected == nil && writes.count == 1 && !presented.wrappedValue)
        selected = 9
        precondition(presented.wrappedValue)
        let second = Transaction(animation: .easeIn(duration: 0.25))
        presented.transaction(second).wrappedValue = false
        precondition(selected == nil && writes.count == 2 && writes[1].1.animation == second.animation)
        precondition(!writes[1].1.disablesAnimations && !writes[1].1.isContinuous)
        print("NAVIGATION_ITEM_BINDING_SDK_PASS forwarded=2 redundant_nil=0 true_noop=2 replacement=preserved")
    }
}
