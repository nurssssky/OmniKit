import CompatibilityFixture

@main
struct TextDrawingOptionsHostClient {
    static func main() {
        typealias Options = Text.Layout.DrawingOptions
        var checks = 0
        func check(_ actual: Bool, _ label: String) {
            precondition(actual, label)
            checks += 1
        }
        let named = Options.disablesSubpixelQuantization
        check(named.rawValue == 1, "named option")
        for bits: UInt32 in [0, 1, 2, 3, 0x80000000, 0x80000001, .max] {
            let option = Options(rawValue: bits)
            check(option.rawValue == bits, "preserve raw bits")
            check(option.contains(named) == (bits & 1 != 0), "named option membership")
            check(option.union(named).rawValue == bits | 1, "union")
            check(option.subtracting(named).rawValue == bits & ~1, "subtract")
        }
        // The preexisting OptionSet witness is still sufficient for a
        // separately compiled generic client, even when no direct raw
        // initializer symbol is present in the provider library.
        func throughWitness<O: OptionSet>(_ raw: O.RawValue, as: O.Type) -> O {
            O(rawValue: raw)
        }
        check(throughWitness(UInt32(3), as: Options.self).rawValue == 3, "generic initializer witness")
        print("TEXT_DRAWING_OPTIONS_SOURCE_LINK_PASS checks=\(checks)")
    }
}
