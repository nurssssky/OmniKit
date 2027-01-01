import SwiftUI
import UIKit

private struct RankKey: ContainerValueKey {
    static let defaultValue = 13
}

private struct LabelKey: ContainerValueKey {
    static let defaultValue: String? = "unset"
}

private extension ContainerValues {
    var rank: Int {
        get { self[RankKey.self] }
        set { self[RankKey.self] = newValue }
    }

    var rowLabel: String? {
        get { self[LabelKey.self] }
        set { self[LabelKey.self] = newValue }
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifySubviews() {
        let items = Group {
            Color.red.frame(width: 8, height: 7)
                .containerValue(\.rank, 2)
                .containerValue(\.rowLabel, nil)
            Color.blue.frame(width: 11, height: 12)
                .containerValue(\.rowLabel, "B")
            Color.green.frame(width: 9, height: 10)
        }

        func inspect(_ children: SubviewsCollection) -> some View {
            precondition(children.startIndex == 0 && children.endIndex == 3)
            precondition(children.index(before: children.endIndex) == 2)
            precondition(children.index(after: children.startIndex) == 1)
            precondition(children.map { $0.containerValues.rank } == [2, 13, 13])
            precondition(children.map { $0.containerValues.rowLabel } == [nil, "B", "unset"])
            var copy = children[1].containerValues
            copy.rank = 8
            copy.rowLabel = nil
            precondition(copy.rank == 8 && copy.rowLabel == nil)
            precondition(children[1].containerValues.rank == 13 && children[1].containerValues.rowLabel == "B")
            let ids = children.map(\.id)
            precondition(Set(ids).count == 3)
            let tail = children[1..<3]
            precondition(tail.startIndex == 1 && tail.endIndex == 3)
            precondition(tail[1].id == children[1].id && tail[2..<3].first?.id == ids[2])
            return HStack(spacing: 0) {
                tail
                children[0]
            }
        }

        let reordered = Group(subviews: items, transform: inspect)
        let expected = HStack(spacing: 0) {
            Color.blue.frame(width: 11, height: 12)
            Color.green.frame(width: 9, height: 10)
            Color.red.frame(width: 8, height: 7)
        }
        let image = ImageRenderer(content: reordered).uiImage!
        precondition(image.size == CGSize(width: 28, height: 12))
        precondition(image.pngData() == ImageRenderer(content: expected).uiImage!.pngData())
        let passThrough = Group(subviews: items) { children in VStack(spacing: 0) { children } }
        let all = ImageRenderer(content: passThrough).uiImage!
        precondition(all.size == CGSize(width: 11, height: 29))
        var snapshots: [[Int: Subview.ID]] = []
        func snapshot(_ children: SubviewsCollection) -> some View {
            let pairs = children.map { ($0.containerValues.rank, $0.id) }
            snapshots.append(Dictionary(uniqueKeysWithValues: pairs))
            return HStack(spacing: 0) { children }
        }
        func list(_ order: [Int]) -> some View {
            let rows = ForEach(order, id: \.self) { rank in
                Color.red.frame(width: CGFloat(rank), height: 7).containerValue(\.rank, rank)
            }
            return Group(subviews: rows, transform: snapshot)
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 140, height: 90))
        let host = UIHostingController(rootView: list([7, 11, 19]))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.10))
        }
        flush()
        let first = snapshots.last!
        precondition(Set(first.values).count == 3)
        host.rootView = list([19, 7, 23])
        flush()
        let second = snapshots.last!
        precondition(second[11] == nil && second[23] != nil)
        precondition(second[7] == first[7] && second[19] == first[19])
        host.view.removeFromSuperview()
        print("SWIFTUI_SUBVIEWS_PASS children=3 ids=distinct slice=1..<3 values=typed,nil copied=independent pixels=equal reorder=stable")
    }
}
