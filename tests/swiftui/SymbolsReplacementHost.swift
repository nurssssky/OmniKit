import Symbols

// Exercise the public resilient module as an independently compiled client.
// Do not compare particular hash values: Hashable permits collisions.
@inline(never)
func configuration(_ effect: any SymbolEffect) -> SymbolEffectConfiguration {
    effect.configuration
}

let directions: [(ReplaceSymbolEffect, (ReplaceSymbolEffect) -> ReplaceSymbolEffect)] = [
    (.downUp, { $0.downUp }), (.offUp, { $0.offUp }), (.upUp, { $0.upUp })
]
let scopes: [(ReplaceSymbolEffect) -> ReplaceSymbolEffect] = [
    { $0.byLayer }, { $0.wholeSymbol }
]

var replacements: [ReplaceSymbolEffect] = []
for (direction, applyDirection) in directions {
    for applyScope in scopes {
        let value = applyScope(direction)
        precondition(value == applyDirection(applyScope(.replace)), "modifier order lost state")
        replacements.append(value)
    }
}

let magic = replacements.map { ReplaceSymbolEffect.replace.magic(fallback: $0) }
let plainConfigurations = replacements.map { configuration($0) }
let magicConfigurations = magic.map { configuration($0) }
precondition(Set(replacements).count == 6, "replacement values lost direction or scope")
precondition(Set(magic).count == 6, "magic values lost fallback direction or scope")
precondition(Set(plainConfigurations).count == 6, "replacement configuration lost state")
precondition(Set(magicConfigurations).count == 6, "magic configuration lost fallback state")
precondition(Set(plainConfigurations).isDisjoint(with: magicConfigurations),
             "magic and plain effects have the same configuration")

// A configured receiver must not override the supplied fallback. Use freshly
// composed keys, not just the instances that populated the dictionaries.
let effectIDs = Dictionary(uniqueKeysWithValues: magic.enumerated().map { ($1, $0) })
let configurationIDs = Dictionary(uniqueKeysWithValues: magicConfigurations.enumerated().map { ($1, $0) })
var cases = 0
for receiver in replacements {
    for (index, fallback) in replacements.enumerated() {
        let candidate = receiver.magic(fallback: fallback)
        precondition(effectIDs[candidate] == index, "wrong fallback effect value")
        precondition(configurationIDs[configuration(candidate)] == index, "wrong fallback configuration")
        cases += 1
    }
}
print("SYMBOLS_REPLACEMENT_PASS directions=3 scopes=2 receiver_fallback=\(cases)")
