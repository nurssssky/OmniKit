import SwiftUI
import BackportHost

@main
struct GeometryChangeHostClient {
    static func main() {
        let base = Color.clear
        var checks = 0
        var widths: [Int] = []
        let single = base.onGeometryChange(for: Int.self, of: { $0.width * 2 },
                                           action: { widths.append($0) })
        single.deliver(previous: single)
        precondition(widths == [34]); checks += 1

        var optionalValues: [String?] = []
        let optional = base.onGeometryChange(for: Optional<String>.self) { geometry in
            geometry.width == 3 ? "before" : nil
        } action: { optionalValues.append($0) }
        optional.deliver(previous: optional)
        precondition(optionalValues == [nil]); checks += 1

        var nonemptyValues: [String?] = []
        let nonempty = base.onGeometryChange(for: Optional<String>.self) { geometry in
            geometry.width == 3 ? nil : "after"
        } action: { nonemptyValues.append($0) }
        nonempty.deliver(previous: nonempty)
        precondition(nonemptyValues == ["after"]); checks += 1

        var tuples: [(Int, Int)] = []
        let two = base.onGeometryChange(for: Int.self) { $0.width * 3 } action: { old, new in
            tuples.append((old, new))
        }
        two.deliver(previous: two)
        precondition(tuples.count == 1 && tuples[0] == (9, 51)); checks += 1

        // Fixed closure arity and exact type inference through a generic
        // caller, including a false Boolean distinct from the old value.
        func observer<V: View, T: Equatable & Sendable>(
            _ view: V, _ type: T.Type,
            _ map: @escaping @Sendable (GeometryProxy) -> T,
            _ action: @escaping (T) -> Void
        ) -> some View {
            view.onGeometryChange(for: type, of: map, action: action)
        }
        var flags: [Bool] = []
        let generic = observer(base, Bool.self, { $0.width < 5 }, { flags.append($0) })
        generic.deliver(previous: generic)
        precondition(flags == [false]); checks += 1
        print("GEOMETRY_CHANGE_HOST_PASS cases=\(checks) new-only=true old-new=preserved model=forwarding")
    }
}
