import SwiftUI
import UIKit

private struct InvalidationReasonProbe: View {
    @Environment(\.redactionReasons) private var reasons
    let record: (RedactionReasons) -> Void

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .onAppear { record(reasons) }
            .onChange(of: reasons) { value in record(value) }
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyInvalidatableContent() {
        let marker = RedactionReasons.invalidated
        precondition(!marker.isEmpty && marker.intersection([.placeholder, .privacy]).isEmpty,
                     "invalidation must not alias native redaction reasons")

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 240, height: 80))
        var seenReasons: RedactionReasons?
        var appearances = 0

        func tile(_ title: String, _ color: Color) -> some View {
            VStack(spacing: 2) {
                color.frame(width: 38, height: 20)
                Text(title).font(.system(size: 12)).foregroundColor(.black)
            }
            .frame(width: 50, height: 44)
            .privacySensitive()
        }

        func fixture(_ reasons: RedactionReasons, enabled: Bool) -> some View {
            HStack(spacing: 4) {
                tile("Marked", .red)
                    .onAppear { appearances += 1 }
                    .invalidatableContent(enabled)
                    .invalidatableContent(enabled)
                tile("Off", .green).invalidatableContent(false)
                tile("Other", .orange)
                // No invalidation treatment on an unmarked sibling,
                // or on a marked view with the outer reason removed.
                tile("Clear", .blue)
                    .invalidatableContent()
                    .unredacted()
                InvalidationReasonProbe { seenReasons = $0 }
            }
            .redacted(reason: reasons)
        }

        // Reference intentionally uses only SwiftUI 16 operations. In
        // particular the legacy renderer must not change unmarked pixels
        // when only the compatibility marker is present.
        func reference(_ reasons: RedactionReasons, stale: Bool) -> some View {
            HStack(spacing: 4) {
                tile("Marked", .red).opacity(stale ? 0.55 : 1)
                tile("Off", .green)
                tile("Other", .orange)
                tile("Clear", .blue).unredacted()
                Color.clear.frame(width: 0, height: 0)
            }
            .redacted(reason: reasons)
        }

        func prepare(_ view: UIView) {
            view.frame = window.bounds
            view.backgroundColor = .white
            window.addSubview(view)
            view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.10))
        }

        func snapshot(_ view: UIView) -> Data {
            view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.10))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.preferredRange = .standard
            return UIGraphicsImageRenderer(bounds: view.bounds, format: format)
                .image { view.layer.render(in: $0.cgContext) }.pngData()!
        }

        func referenceImage(_ reasons: RedactionReasons = [], stale: Bool) -> Data {
            let comparison = UIHostingController(rootView: reference(reasons, stale: stale))
            prepare(comparison.view)
            defer { comparison.view.removeFromSuperview() }
            return snapshot(comparison.view)
        }

        let host = UIHostingController(rootView: fixture([], enabled: true))
        prepare(host.view)
        defer { host.view.removeFromSuperview() }

        let original = snapshot(host.view)
        precondition(original == referenceImage(stale: false))
        precondition(seenReasons == [])

        host.rootView = fixture(marker, enabled: true)
        let stale = snapshot(host.view)
        precondition(seenReasons?.contains(marker) == true,
                     "native iOS 16 must preserve the marker in the environment")
        precondition(stale != original && stale == referenceImage(stale: true),
                     "only marked content should dim, once even when nested")

        host.rootView = fixture(marker, enabled: false)
        precondition(snapshot(host.view) == original,
                     "disabling invalidatable content should restore the original appearance")

        host.rootView = fixture([], enabled: true)
        precondition(snapshot(host.view) == original,
                     "clearing the marker should restore the original appearance")

        host.rootView = fixture(.placeholder, enabled: true)
        let placeholder = snapshot(host.view)
        precondition(placeholder == referenceImage(.placeholder, stale: false),
                     "existing native redaction should be preserved")
        host.rootView = fixture([.placeholder, marker], enabled: true)
        precondition(snapshot(host.view) == placeholder,
                     "the new reason should not override native placeholder redaction")
        precondition(seenReasons?.contains(marker) == true)

        host.rootView = fixture(.privacy, enabled: true)
        let privacy = snapshot(host.view)
        precondition(privacy == referenceImage(.privacy, stale: false),
                     "existing native privacy treatment should be preserved")
        host.rootView = fixture([.privacy, marker], enabled: true)
        precondition(snapshot(host.view) == privacy,
                     "the new reason should not override native privacy redaction")
        precondition(seenReasons?.contains(marker) == true)

        host.rootView = fixture([], enabled: true)
        precondition(snapshot(host.view) == original)
        precondition(appearances == 1, "stateful content must retain identity")
        print("SWIFTUI_INVALIDATABLE_PASS enabled=conditional nested=once restored=true native_redaction=preserved")
    }
}
