import SwiftUI
import UIKit

extension SwiftUIClient {
    @MainActor
    static func verifyInitialScrollIDPosition() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 240, height: 240))
        func fixture(_ selected: Int?, lazy: Bool) -> some View {
            HStack(spacing: 0) {
                if lazy {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(0..<10) { index in
                                Color.red.frame(width: 80, height: 40).id(index)
                            }
                        }
                    }
                    .frame(width: 80, height: 100)
                    .scrollPosition(id: .constant(selected), anchor: .top)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(0..<10) { index in
                                Color.blue.frame(width: 80, height: 40).id(index)
                            }
                        }
                    }
                    .frame(width: 80, height: 100)
                    .scrollPosition(id: .constant(selected), anchor: .top)
                }
            }
        }

        func scrolls(in view: UIView) -> [UIScrollView] {
            if let scroll = view as? UIScrollView { return [scroll] }
            return view.subviews.flatMap { scrolls(in: $0) }
        }

        func flush(_ view: UIView) {
            view.setNeedsLayout()
            view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.20))
        }

        func verify(_ scroll: UIScrollView, y: CGFloat) {
            precondition(abs(scroll.contentOffset.y - y) < 1,
                         "expected y=\(y), actual=\(scroll.contentOffset.y)")
        }

        let host = UIHostingController(rootView: fixture(3, lazy: false))
        host.view.frame = window.bounds
        window.addSubview(host.view)
        flush(host.view)
        guard let scroll = scrolls(in: host.view).first else {
            preconditionFailure("missing scroll view")
        }
        verify(scroll, y: 120)

        host.rootView = fixture(5, lazy: false)
        flush(host.view)
        verify(scroll, y: 200)
        host.rootView = fixture(nil, lazy: false)
        flush(host.view)
        verify(scroll, y: 200)

        host.view.removeFromSuperview()
        flush(host.view)
        host.rootView = fixture(2, lazy: false)
        window.addSubview(host.view)
        flush(host.view)
        guard let reattached = scrolls(in: host.view).first else {
            preconditionFailure("missing reattached scroll view")
        }
        verify(reattached, y: 80)
        host.view.removeFromSuperview()

        // Separate native lazy scroll starts with a nonnil selected ID.
        let lazyHost = UIHostingController(rootView: fixture(6, lazy: true))
        lazyHost.view.frame = window.bounds
        window.addSubview(lazyHost.view)
        flush(lazyHost.view)
        guard let lazyScroll = scrolls(in: lazyHost.view).first else {
            preconditionFailure("missing lazy scroll view")
        }
        verify(lazyScroll, y: 240)
        lazyHost.view.removeFromSuperview()

        // Change the selected ID before the initial deferred turn. The
        // latest request wins rather than the old captured appearance ID.
        let latestHost = UIHostingController(rootView: fixture(1, lazy: false))
        latestHost.view.frame = window.bounds
        window.addSubview(latestHost.view)
        latestHost.view.layoutIfNeeded()
        latestHost.rootView = fixture(4, lazy: false)
        flush(latestHost.view)
        guard let latestScroll = scrolls(in: latestHost.view).first else {
            preconditionFailure("missing latest-request scroll view")
        }
        verify(latestScroll, y: 160)
        latestHost.view.removeFromSuperview()

        let nilHost = UIHostingController(rootView: fixture(nil, lazy: true))
        nilHost.view.frame = window.bounds
        window.addSubview(nilHost.view)
        flush(nilHost.view)
        guard let nilScroll = scrolls(in: nilHost.view).first else {
            preconditionFailure("missing nil scroll view")
        }
        verify(nilScroll, y: 0)
        nilHost.view.removeFromSuperview()
        print("SWIFTUI_INITIAL_SCROLL_ID_PASS initial=120 update=200 nil=unchanged reattach=80 lazy=240 latest=160 nil_initial=0")
    }
}
