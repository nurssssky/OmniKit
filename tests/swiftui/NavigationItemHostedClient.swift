import Combine
import SwiftUI
import UIKit

private final class NavigationItemHostedLog: ObservableObject {
    @Published var selected: Int?
    var nativeWrites: [(Int?, Transaction)] = []
    var presented: [Int] = []
    var activeItem: Int?
    var dismissCurrent: (() -> Void)?

    var itemBinding: Binding<Int?> {
        Binding(get: { self.selected }, set: { value, transaction in
            self.nativeWrites.append((value, transaction))
            self.selected = value
        })
    }

    // Only the owner writes this property directly. Calls made by the
    // SwiftUI navigation adapter are separately observed through itemBinding.
    func choose(_ item: Int?) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { selected = item }
    }

    func report(_ value: Int, dismiss: @escaping () -> Void) {
        presented.append(value)
        activeItem = value
        dismissCurrent = dismiss
    }

    func disappeared(_ value: Int) {
        if activeItem == value {
            activeItem = nil
            dismissCurrent = nil
        }
    }
}

private enum NavigationSwatch: Int, CaseIterable {
    case root, seven, eight, nine

    var color: Color {
        switch self {
        case .root: return Color(.sRGB, red: 1, green: 0, blue: 0)
        case .seven: return Color(.sRGB, red: 0, green: 1, blue: 0)
        case .eight: return Color(.sRGB, red: 0, green: 0, blue: 1)
        case .nine: return Color(.sRGB, red: 1, green: 1, blue: 0)
        }
    }
}

private struct NavigationItemOwnedDestination: View {
    let value: Int
    let log: NavigationItemHostedLog
    @Environment(\.dismiss) private var dismiss

    private var swatch: NavigationSwatch {
        switch value {
        case 7: return .seven
        case 8: return .eight
        case 9: return .nine
        default: preconditionFailure("Unexpected owned destination value")
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Destination \(value)")
            swatch.color.frame(width: 120, height: 100)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Destination \(value)")
        .onAppear { log.report(value, dismiss: { dismiss() }) }
        .onChange(of: value) { newValue in
            log.report(newValue, dismiss: { dismiss() })
        }
        .onDisappear { log.disappeared(value) }
    }
}

private struct NavigationItemOwnedRoot: View {
    @ObservedObject var log: NavigationItemHostedLog

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Owned navigation root")
                NavigationSwatch.root.color.frame(width: 120, height: 100)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Owned root")
            // Real public item overload, not the direct provider Binding
            // helper. The actual NavigationStack must present/pop content.
            .navigationDestination(item: log.itemBinding) { item in
                NavigationItemOwnedDestination(value: item, log: log)
            }
        }
        .environment(\.colorScheme, .light)
    }
}

@MainActor
private func navigationSwatchCounts(_ view: UIView) -> [Int] {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.preferredRange = .standard
    format.opaque = true
    let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image {
        view.layer.render(in: $0.cgContext)
    }
    guard let cg = image.cgImage, cg.width > 0, cg.height > 0 else {
        preconditionFailure("Owned navigation capture missing")
    }
    var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
    bytes.withUnsafeMutableBytes { raw in
        let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let copy = CGContext(data: raw.baseAddress, width: cg.width, height: cg.height,
                             bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: flags)!
        copy.draw(cg, in: CGRect(x: 0, y: 0, width: CGFloat(cg.width), height: CGFloat(cg.height)))
    }
    var counts = Array(repeating: 0, count: NavigationSwatch.allCases.count)
    // Large saturated swatches are independent of text rendering,
    // localized titles or small blue system navigation bar affordances.
    for i in stride(from: 0, to: bytes.count, by: 4) {
        let r = bytes[i], g = bytes[i + 1], b = bytes[i + 2]
        if r > 170 && g < 100 && b < 100 {
            counts[NavigationSwatch.root.rawValue] += 1
        } else if g > 170 && r < 100 && b < 100 {
            counts[NavigationSwatch.seven.rawValue] += 1
        } else if b > 170 && r < 100 && g < 100 {
            counts[NavigationSwatch.eight.rawValue] += 1
        } else if r > 170 && g > 170 && b < 100 {
            counts[NavigationSwatch.nine.rawValue] += 1
        }
    }
    return counts
}

extension SwiftUIClient {
    @MainActor
    static func verifyNavigationItemHosted() {
        let log = NavigationItemHostedLog()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let host = UIHostingController(rootView: NavigationItemOwnedRoot(log: log))
        window.rootViewController = host
        host.view.backgroundColor = .white
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        defer {
            log.dismissCurrent = nil
            window.isHidden = true
            window.rootViewController = nil
        }

        // A nonempty destination callback alone does not prove a visibly
        // pushed screen. Require its large colored region and disappearance
        // of the other fixture regions in two consecutive actual captures.
        func waitVisible(_ label: String, _ swatch: NavigationSwatch,
                         ready: () -> Bool = { true }) {
            var consecutive = 0
            var last: [Int] = []
            let deadline = ProcessInfo.processInfo.systemUptime + 5
            repeat {
                window.layoutIfNeeded()
                host.view.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.035))
                host.view.layoutIfNeeded()
                last = navigationSwatchCounts(host.view)
                let other = last.enumerated().filter { $0.offset != swatch.rawValue }.map(\.element)
                if last[swatch.rawValue] > 4_000 && other.allSatisfy({ $0 < 1_000 }) && ready() {
                    consecutive += 1
                    if consecutive >= 2 { return }
                } else {
                    consecutive = 0
                }
            } while ProcessInfo.processInfo.systemUptime < deadline
            preconditionFailure("Owned navigation \(label) did not settle: color coverage=\(last) item=\(String(describing: log.selected)) active=\(String(describing: log.activeItem)) writes=\(log.nativeWrites.count)")
        }

        precondition(host.view.window === window, "Owned navigation host not mounted in its test window")
        waitVisible("initial root", .root) { log.selected == nil && log.nativeWrites.isEmpty }
        precondition(log.presented.isEmpty, "A nil item created a destination")

        log.choose(7)
        waitVisible("item 7 push", .seven) {
            log.selected == 7 && log.activeItem == 7 && log.dismissCurrent != nil
        }
        precondition(log.nativeWrites.isEmpty)

        // The Boolean compatibility adapter must retain the item-driven
        // destination even if a different non-nil item replaces the first.
        log.choose(8)
        waitVisible("non-nil replacement 8", .eight) {
            log.selected == 8 && log.activeItem == 8 && log.dismissCurrent != nil
        }
        precondition(log.nativeWrites.isEmpty && log.presented.contains(7) && log.presented.contains(8),
                     "Non-nil replacement wrote the binding or lost destination content")

        // Invoke the documented DismissAction obtained inside the actual
        // visible destination. This is native SwiftUI navigation, not a
        // fabricated back button tap or direct mutation of selected.
        let firstDismiss = log.dismissCurrent!
        firstDismiss()
        waitVisible("native destination dismissal", .root) {
            log.selected == nil && log.nativeWrites.count == 1
        }
        precondition(log.nativeWrites[0].0 == nil, "Native pop did not clear the bound item")
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(log.nativeWrites.count == 1, "Native pop cleared the item more than once")

        log.choose(9)
        waitVisible("item 9 push", .nine) {
            log.selected == 9 && log.activeItem == 9 && log.dismissCurrent != nil
        }
        precondition(log.nativeWrites.count == 1)

        // A caller-driven nil assignment should pop, without a stale/redundant
        // nil write back through the transaction-aware navigation binding.
        log.choose(nil)
        waitVisible("caller nil pop", .root) { log.selected == nil && log.nativeWrites.count == 1 }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(log.nativeWrites.count == 1, "Caller-driven nil pop redundantly wrote nil")

        // Re-present a previously dismissed value and dismiss using the new
        // destination's own action; no stale presentation/session may survive.
        log.choose(7)
        waitVisible("reopen item 7", .seven) {
            log.selected == 7 && log.activeItem == 7 && log.dismissCurrent != nil
        }
        precondition(log.nativeWrites.count == 1)
        let reopenedDismiss = log.dismissCurrent!
        reopenedDismiss()
        waitVisible("reopened native dismissal", .root) {
            log.selected == nil && log.nativeWrites.count == 2
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        precondition(log.nativeWrites.count == 2 && log.nativeWrites.allSatisfy { $0.0 == nil },
                     "Only the two real native dismissals may clear the item binding")

        print("SWIFTUI_NAVIGATION_ITEM_HOSTED_PASS initial=7 replacement=8 nativePop=nil:once callerNil=no_duplicate reopened=7 visible=colors")
    }
}
