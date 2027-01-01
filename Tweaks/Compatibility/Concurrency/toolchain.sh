# Shared by the optional provider build and its explicitly linked device client.
: "${THEOS:?Set THEOS to the Linux Theos installation}"
darwin_bundle="${OMNIKIT_DARWIN_BUNDLE:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}"
modern_sdk="$darwin_bundle/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk"
swift_resources="$darwin_bundle/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift"
OMNIKIT_LDID="$THEOS/toolchain/linux/iphone/bin/ldid"
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

compile_client() {
    local minimum=$1
    shift
    "${OMNIKIT_SWIFT6:-swiftc}" -sdk "$modern_sdk" -resource-dir "$swift_resources" \
        -target "arm64-apple-ios$minimum" -parse-as-library -swift-version 5 \
        -Xfrontend -disable-force-load-symbols -emit-object "$@"
}

link_client() {
    local legacy_sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
    "${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}" -arch arm64 \
        -platform_version ios 16.0 16.5 -syslibroot "$legacy_sdk" \
        -L"$legacy_sdk/usr/lib/swift" -ignore_auto_link "$@" \
        -lswiftCore -lswift_Concurrency -lSystem
}
