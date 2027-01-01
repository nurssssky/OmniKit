#!/usr/bin/env bash
# Build `/var/jb/tmp/np/libSwiftUIc.dylib`, the SwiftUI path-rewrite carrier,
# with real Swift 5.8 bodies for the Swift 6 SwiftUI symbols Claude calls.
#
# The carrier re-exports the iPhoneOS 16.5 SwiftUI TBD and exports every one
# of the 627 missing SwiftUI symbols Claude imports.  A zero data alias is
# only a loader-level placeholder (a call into it raises SIGILL), so every
# symbol Claude is seen to execute gets a real body:
#
#   State and subviews           Shared adapters     (Tweaks/Compatibility/SwiftUI)
#   Protocol descriptors         Swift 5.8 protocols  (Protocols.swift)
#   onChange overloads           SwiftUI modifier     (OnChange.swift)
#   WindowGroup initializer      SwiftUI scene        (WindowGroupContent.swift)
#
# Everything else keeps its zero stub from the original carrier.
#
# Usage: ./build-carrier.sh [--push | --fixture OUTPUT_DIRECTORY]
#   --push  scp the built dylib to the iPad as /var/jb/tmp/np/libSwiftUIc.dylib
#   --fixture  link a private copy for the standalone change probe
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)

sdk="$HOME/.cache/omnikit-theos/sdks/iPhoneOS16.5.sdk"
toolchain="$HOME/.cache/omnikit-theos/toolchain/linux/iphone"
frontend="$toolchain/bin/swift-frontend"
clang="$toolchain/bin/clang"
ld64_lld="$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld"
ldid="$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid"
[[ -x "$ldid" ]] || ldid="$toolchain/bin/ldid"
localize="$here/../../../../Tweaks/Compatibility/SwiftCore/localize.py"
install_name="/var/jb/tmp/np/libSwiftUIc.dylib"
output="$here/libSwiftUIc.dylib"
case "${1:-}" in
    --fixture)
        [[ $# == 2 && -n "$2" ]] || exit 2
        install_name="@rpath/libOmniChange.dylib"
        output="$2/libOmniChange.dylib"
        ;;
    --push) [[ $# == 1 ]] || exit 2 ;;
    "") ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
esac

for tool in "$frontend" "$clang" "$ld64_lld" "$ldid"; do
    [[ -x "$tool" ]] || { echo "FAIL: missing tool $tool" >&2; exit 1; }
done
[[ -d "$sdk" ]] || { echo "FAIL: missing SDK $sdk" >&2; exit 1; }
if [[ $("$frontend" -version) != "Swift version 5.8 (swift-5.8-RELEASE)"* ]]; then
    echo 'Requires the Swift 5.8 release compiler' >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
compile() {
    "$frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
        -resource-dir "$toolchain/lib/swift" "$@"
}

shared="$here/../../../../Tweaks/Compatibility/SwiftUI"
real_exports=()
objects=()
# Protocol declarations: compile against the iOS 16.5 SwiftUI.swiftmodule and
# a UIKit.swiftmodule augmented with `public protocol UIMutableTraits {}` so
# base/associated conformances bind to the real iOS 16 descriptors.
cat > "$work/Observation.swiftinterface" <<'EOF'
// swift-interface-format-version: 1.0
// swift-module-flags: -module-name Observation -enable-library-evolution -swift-version 5
public protocol Observable {}
EOF
mkdir -p "$work/Observation.swiftmodule"
compile -compile-module-from-interface "$work/Observation.swiftinterface" \
    -module-name Observation -o "$work/Observation.swiftmodule/arm64-apple-ios.swiftmodule"
# Use the same non-SDK module boundary as the opt-in SwiftUI target. The
# fixture must not supply a second definition of a DynamicProperty or trait.
compile -I "$work" -parse-as-library -enable-library-evolution -swift-version 5 -O \
    -module-name OmniKitSwiftUI -module-abi-name SwiftUI \
    "$shared/"{LazyState,Bindable,ContainerValues,Subview,SubviewsCollection,GroupSubviews}.swift \
    -c -o "$work/SharedViews.o"
objects+=("$work/SharedViews.o")
llvm-nm -gjU "$work/SharedViews.o" | sort -u > "$work/shared.actual"
read -r group_source group_target < <(grep '5GroupVAAE8subviews' "$shared/aliases.txt")
grep -Fxq "$group_source" "$work/shared.actual"
grep -E '7SwiftUI(9LazyStateV|8BindableV|15ContainerValuesV|17ContainerValueKey|18SubviewsCollectionV|7SubviewV|22GroupElementsOfContentV|23SubviewsCollectionSliceV|30_ContainerValueWritingModifierV|5GroupV8subviews)' \
    "$here/swiftui-stubs.txt" | sort > "$work/shared.expected"
{ cat "$work/shared.actual"; echo "$group_target"; } | sort -u > "$work/shared.available"
diff -u "$work/shared.expected" <(comm -12 "$work/shared.expected" "$work/shared.available")
mapfile -t shared_exports < "$work/shared.expected"
real_exports+=("${shared_exports[@]}")

uikit_if="$sdk/usr/lib/swift/UIKit.swiftmodule/arm64-apple-ios.swiftinterface"
swiftui_if="$sdk/System/Library/Frameworks/SwiftUI.framework/Modules/SwiftUI.swiftmodule/arm64-apple-ios.swiftinterface"
{ cat "$uikit_if"; printf '\npublic protocol UIMutableTraits {}\n'; } > "$work/UIKit.swiftinterface"
mkdir -p "$work/UIKit.swiftmodule"
compile -compile-module-from-interface "$work/UIKit.swiftinterface" \
    -module-name UIKit -o "$work/UIKit.swiftmodule/arm64-apple-ios.swiftmodule"
compile -I "$work" -compile-module-from-interface "$swiftui_if" \
    -module-name SwiftUI -o "$work/SwiftUI.swiftmodule"
compile -I "$work" -parse-as-library -enable-library-evolution -swift-version 5 -O \
    -module-name SwiftUI -primary-file "$here/Protocols.swift" "$here/Types.swift" "$here/Modifiers.swift" "$work/SwiftUI.swiftmodule" \
    -c -o "$work/Protocols.o"
compile -I "$work" -parse-as-library -enable-library-evolution -swift-version 5 -O \
    -module-name SwiftUI -primary-file "$here/Types.swift" "$here/Protocols.swift" "$here/Modifiers.swift" "$work/SwiftUI.swiftmodule" \
    -c -o "$work/Types.o"
compile -I "$work" -parse-as-library -enable-library-evolution -swift-version 5 -O \
    -module-name SwiftUI -primary-file "$here/Modifiers.swift" "$here/Protocols.swift" "$here/Types.swift" "$work/SwiftUI.swiftmodule" \
    -c -o "$work/Modifiers.o"
compile -parse-as-library -enable-library-evolution -swift-version 5 -O \
    -D OMNIKIT_SWIFTUI_PROVIDER -module-name SwiftUI \
    -primary-file "$here/../../../../Tweaks/Compatibility/SwiftUI/OnChange.swift" "$work/SwiftUI.swiftmodule" \
    -c -o "$work/OnChange.o"
compile -parse-as-library -enable-library-evolution -swift-version 5 -O \
    -D OMNIKIT_SWIFTUI_PROVIDER -module-name SwiftUI \
    -primary-file "$here/../../../../Tweaks/Compatibility/SwiftUI/WindowGroupContent.swift" "$work/SwiftUI.swiftmodule" \
    -c -o "$work/WindowGroupContent.o"
objects+=("$work/Protocols.o" "$work/Types.o" "$work/Modifiers.o" "$work/OnChange.o" "$work/WindowGroupContent.o")
# Keep both function bodies as well as their opaque result descriptors.
grep '4ViewPAAE8onChange2of7initial_' "$here/swiftui-stubs.txt" | sort > "$work/change.expected"
llvm-nm -gU "$work/OnChange.o" | awk '/4ViewPAAE8onChange2of7initial_/ &&
    (($2 == "T" && $3 ~ /lF$/) || ($2 == "S" && $3 ~ /lFQOMQ$/)) {print $3}' | sort > "$work/change.actual"
[[ $(wc -l < "$work/change.expected") == 4 ]]
diff -u "$work/change.expected" "$work/change.actual"
mapfile -t change_exports < "$work/change.actual"
real_exports+=("${change_exports[@]}")
wg_sym="_$(printf '\044')s7SwiftUI11WindowGroupV2id5title11lazyContentACyxGSSSg_AA4TextVSgxyctcfC"
llvm-nm -gU "$work/WindowGroupContent.o" | grep -Fq " T $wg_sym"
real_exports+=("$wg_sym")
for obj in Protocols Types Modifiers; do
    while IFS= read -r sym; do
        [[ -n "$sym" ]] && real_exports+=("$sym")
    done < <(llvm-nm --defined-only "$work/$obj.o" | awk '{print $3}' | grep '^_\$s' | grep '7SwiftUI' | grep -E '(Mp|TL|PTl|Tb|Tn|Tq|VMa|VMn|OMn|QOMQ)$')
done
# Deduplicate real_exports while preserving order
mapfile -t real_exports < <(printf '%s\n' "${real_exports[@]}" | awk '!seen[$0]++')
printf '%s\n' "${real_exports[@]}" > "$work/real.txt"

# Clear N_PEXT on the listed exports and make every other definition local.
{ cat "$work/real.txt"; echo "$group_source"; } > "$work/keep.txt"
for obj in "${objects[@]}"; do
    python3 "$localize" "$obj" "$work/keep.txt"
done

# The zero stubs that remain: every original carrier name without a real body.
grep -v -F -x -f "$work/real.txt" "$here/swiftui-stubs.txt" > "$work/stubs.txt"
{
    printf '/* auto-generated: SwiftUI carrier stubs without a real body */\n'
    while IFS= read -r sym; do
        [[ -z "$sym" || "$sym" == '_omnikit_swiftui_stub_zero' ]] && continue
        printf '__asm__(".globl %s\\n.no_dead_strip %s\\n%s = _omnikit_swiftui_stub_zero\\n");\n' \
            "$sym" "$sym" "$sym"
    done < "$work/stubs.txt"
    printf '__asm__(".globl _omnikit_swiftui_stub_zero\\n.no_dead_strip _omnikit_swiftui_stub_zero\\n'
    printf '.section __TEXT,__const\\n_omnikit_swiftui_stub_zero:\\n.quad 0\\n");\n'
} > "$work/swiftui.c"

"$clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -O2 -c \
    "$work/swiftui.c" -o "$work/swiftui.o"

# The carrier's export set: the real bodies plus the remaining zero aliases.
# The shared zero slot itself is not exported, matching the original carrier.
{ cat "$work/real.txt"; grep -v '^_omnikit_swiftui_stub_zero$' "$work/stubs.txt"; } \
    > "$work/exports.txt"

cat > "$work/libswiftObservation.tbd" <<'EOF'
--- !tapi-tbd
tbd-version:     4
targets:         [ arm64-ios ]
install-name:    '/var/jb/tmp/np/liblibObservationc.dylib'
exports:
  - targets:         [ arm64-ios ]
    symbols:         [ _$s11Observation10ObservableMp ]
...
EOF

"$ld64_lld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    "$work/swiftui.o" "${objects[@]}" -dylib \
    -alias "$group_source" "$group_target" -install_name "$install_name" \
    -reexport_library "$sdk/System/Library/Frameworks/SwiftUI.framework/SwiftUI.tbd" \
    -reexport_library "$sdk/usr/lib/swift/libswiftCore.tbd" \
    -reexport_library "$sdk/usr/lib/swift/libswift_Concurrency.tbd" \
    -exported_symbols_list "$work/exports.txt" -dead_strip \
    -L"$sdk/usr/lib" -L"$sdk/usr/lib/swift" "$work/libswiftObservation.tbd" -framework UIKit -framework CoreGraphics -framework Combine -lswiftUIKit -lSystem -lobjc \
    -o "$work/libSwiftUIc.dylib"
"$ldid" -S "$work/libSwiftUIc.dylib"

# The linked image must export every name in the list and nothing else.
actual=$(llvm-nm -gU "$work/libSwiftUIc.dylib" | awk '{print $3}' | sort)
expected=$(sort "$work/exports.txt")
if [ "$actual" != "$expected" ]; then
    echo "FAIL: export set differs from expected exports" >&2
    diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") >&2 || true
    exit 1
fi
install -Dm755 "$work/libSwiftUIc.dylib" "$output"

if [[ "${1:-}" == "--push" ]]; then
    scp -qO "$here/libSwiftUIc.dylib" ipad:/var/jb/tmp/np/libSwiftUIc.dylib
    ssh ipad 'chmod 755 /var/jb/tmp/np/libSwiftUIc.dylib'
fi
echo "$output"
