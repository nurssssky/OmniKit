import Foundation

extension AttributedString.CharacterView {
    @_silgen_name("$s10Foundation16AttributedStringV13CharacterViewV6_countSivg")
    public func omniCount() -> Int {
        count
    }

    @_silgen_name("$s10Foundation16AttributedStringV13CharacterViewV6_index_8offsetByAC5IndexVAI_SitF")
    public func omniIndex(_ i: Index, offsetBy distance: Int) -> Index {
        index(i, offsetBy: distance)
    }

    @_silgen_name("$s10Foundation16AttributedStringV13CharacterViewV6_index_8offsetBy07limitedH0AC5IndexVSgAJ_SiAJtF")
    public func omniIndex(_ i: Index, offsetBy distance: Int, limitedBy limit: Index) -> Index? {
        index(i, offsetBy: distance, limitedBy: limit)
    }
}

extension AttributedString.UnicodeScalarView {
    @_silgen_name("$s10Foundation16AttributedStringV17UnicodeScalarViewV9_distance4from2toSiAC5IndexV_AJtF")
    public func omniDistance(from start: Index, to end: Index) -> Int {
        distance(from: start, to: end)
    }
}

@_silgen_name("$sSS10FoundationE11_charactersSSAA16AttributedStringV13CharacterViewV_tcfC")
public func omniStringFromCharacters(_ characters: AttributedString.CharacterView) -> String {
    String(characters)
}
