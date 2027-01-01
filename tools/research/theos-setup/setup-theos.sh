#!/usr/bin/env bash
# Set up the pinned Linux Theos + iPhoneOS 16.5 SDK + Swift 5.8 toolchain
# matching .github/workflows/symbols.yml.
#
# Usage:
#   ./setup-theos.sh [--check] [--dir PATH] [--sdk-from PATH]
#
# Default directory: ${THEOS_DIR:-$HOME/.cache/omnikit-theos}
set -euo pipefail

THEOS_DIR="${THEOS_DIR:-$HOME/.cache/omnikit-theos}"
THEOS_REVISION="8167f59de02fd32cf45b16bfcb1330dfa5c9974c"
SDK_REVISION="0222fd5413cf4b9af096f37b4621afa2688572f7"
SWIFT_URL="https://github.com/kabiroberai/swift-toolchain-linux/releases/download/v2.3.0/swift-5.8-ubuntu20.04.tar.xz"
SWIFT_SHA256="c6e310dbc9214ec26cef19986a493638d45acd942e15a9e14d19dfe099360b9a"
LD64_LLD_DEFAULT="$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld"
OMNIKIT_LDID_DEFAULT="$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid"

CHECK_ONLY=0
SDK_FROM=""
while (($# > 0)); do
    case "$1" in
        --check)
            CHECK_ONLY=1
            shift
            ;;
        --dir)
            [[ $# -ge 2 ]] || { echo "ERROR: --dir requires a path" >&2; exit 2; }
            THEOS_DIR="$2"
            shift 2
            ;;
        --sdk-from)
            [[ $# -ge 2 ]] || { echo "ERROR: --sdk-from requires a path" >&2; exit 2; }
            SDK_FROM="$2"
            shift 2
            ;;
        -h|--help)
            sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "ERROR: unknown argument: $1" >&2
            exit 2
            ;;
    esac
done

REQUIRED_HOST_TOOLS=(git curl tar xz sha256sum make fakeroot dpkg-deb perl python3)
OPTIONAL_HOST_TOOLS=(clang llvm-nm llvm-objdump)

missing_required=0
check_host_tools() {
    echo "Host tools:"
    for tool in "${REQUIRED_HOST_TOOLS[@]}"; do
        if command -v "$tool" >/dev/null 2>&1; then
            printf '  [ok] %s (%s)\n' "$tool" "$(command -v "$tool")"
        else
            printf '  [missing] %s\n' "$tool"
            missing_required=1
        fi
    done
    for tool in "${OPTIONAL_HOST_TOOLS[@]}"; do
        if command -v "$tool" >/dev/null 2>&1; then
            printf '  [ok] %s (%s)\n' "$tool" "$(command -v "$tool")"
        else
            printf '  [warn] %s not found on PATH (needed by carrier/research scripts)\n' "$tool"
        fi
    done
}

find_ldid() {
    if [[ -x "$THEOS_DIR/toolchain/linux/iphone/bin/ldid" ]]; then
        printf '%s\n' "$THEOS_DIR/toolchain/linux/iphone/bin/ldid"
    elif [[ -x "$OMNIKIT_LDID_DEFAULT" ]]; then
        printf '%s\n' "$OMNIKIT_LDID_DEFAULT"
    elif command -v ldid >/dev/null 2>&1; then
        command -v ldid
    fi
}

print_status() {
    local ok=1
    echo "OmniKit Theos layout ($THEOS_DIR):"

    if [[ -f "$THEOS_DIR/makefiles/common.mk" ]]; then
        local rev="unknown"
        if [[ -d "$THEOS_DIR/.git" ]]; then
            rev=$(git -C "$THEOS_DIR" rev-parse HEAD 2>/dev/null || echo "unknown")
        fi
        if [[ "$rev" == "$THEOS_REVISION" ]]; then
            printf '  [ok] Theos (%s)\n' "$rev"
        else
            printf '  [warn] Theos present at %s (pinned: %s)\n' "$rev" "$THEOS_REVISION"
        fi
    else
        printf '  [missing] Theos (%s/makefiles/common.mk)\n' "$THEOS_DIR"
        ok=0
    fi

    local sdk="$THEOS_DIR/sdks/iPhoneOS16.5.sdk"
    if [[ -d "$sdk" ]]; then
        # A partial directory can survive an interrupted setup. Check the
        # actual interface inputs required by the SwiftUI witness and
        # StaticArrays builds, without assuming the SDK's exact provenance.
        local sdk_ok=1 relative
        if ! [[ -f "$sdk/SDKSettings.plist" && -r "$sdk/SDKSettings.plist" && -s "$sdk/SDKSettings.plist" ]] &&
           ! [[ -f "$sdk/SDKSettings.json" && -r "$sdk/SDKSettings.json" && -s "$sdk/SDKSettings.json" ]]; then
            printf '  [missing] SDKSettings.plist or SDKSettings.json in %s\n' "$sdk"
            sdk_ok=0
        fi
        for relative in \
            usr/lib/swift/Swift.swiftmodule/arm64-apple-ios.swiftinterface \
            System/Library/Frameworks/SwiftUI.framework/Modules/SwiftUI.swiftmodule/arm64-apple-ios.swiftinterface; do
            if ! [[ -f "$sdk/$relative" && -r "$sdk/$relative" && -s "$sdk/$relative" ]]; then
                printf '  [missing] readable nonempty SDK interface (%s/%s)\n' "$sdk" "$relative"
                sdk_ok=0
            fi
        done
        if ((sdk_ok == 1)); then
            printf '  [ok] iPhoneOS16.5.sdk (required files present; not a compile test)\n'
        else
            ok=0
        fi
    else
        printf '  [missing] iPhoneOS16.5.sdk (%s/sdks/iPhoneOS16.5.sdk)\n' "$THEOS_DIR"
        ok=0
    fi

    local swift_frontend="$THEOS_DIR/toolchain/linux/iphone/bin/swift-frontend"
    local swift_driver="$THEOS_DIR/toolchain/swift/bin/swiftc"
    if [[ -x "$swift_frontend" && -x "$swift_driver" ]]; then
        local ver line driver_version="" compat_env=""
        [[ -d "$THEOS_DIR/compat" ]] && compat_env="$THEOS_DIR/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
        if ver=$(LD_LIBRARY_PATH="${compat_env:-${LD_LIBRARY_PATH:-}}" "$swift_driver" --version 2>&1); then
            while IFS= read -r line; do
                if [[ "$line" =~ ^(Apple[[:space:]])?Swift[[:space:]]version[[:space:]]5\.8(\.[0-9]+)?([[:space:]]|$) ]]; then
                    driver_version="$line"
                    break
                fi
            done <<< "$ver"
            if [[ -n "$driver_version" ]]; then
                printf '  [ok] Swift 5.8 driver (%s)\n' "$driver_version"
            else
                printf '  [warn] expected Swift 5.8 driver: %s\n' "${ver%%$'\n'*}"
                ok=0
            fi
        else
            printf '  [warn] Swift driver exists but failed to run: %s\n' "$ver"
            ok=0
        fi
        # Match the direct frontend constraint in build-static-arrays.sh.
        # The host driver's version alone does not establish this.
        if ver=$(LD_LIBRARY_PATH="${compat_env:-${LD_LIBRARY_PATH:-}}" "$swift_frontend" -version); then
            if [[ "$ver" == "Swift version 5.8 (swift-5.8-RELEASE)"* ]]; then
                printf '  [ok] Swift 5.8 release frontend (%s)\n' "${ver%%$'\n'*}"
            else
                printf '  [warn] expected Swift 5.8 release frontend: %s\n' "${ver%%$'\n'*}"
                ok=0
            fi
        else
            printf '  [warn] Swift frontend exists but failed to run: %s\n' "$ver"
            ok=0
        fi
    else
        printf '  [missing] Swift 5.8 toolchain (%s)\n' "$swift_frontend"
        ok=0
    fi

    local ldid_path
    ldid_path=$(find_ldid || true)
    if [[ -n "$ldid_path" ]]; then
        printf '  [ok] ldid (%s)\n' "$ldid_path"
    else
        printf '  [warn] ldid not found (carrier scripts check %s)\n' "$OMNIKIT_LDID_DEFAULT"
    fi

    if [[ -x "$LD64_LLD_DEFAULT" ]]; then
        printf '  [ok] ld64.lld (%s)\n' "$LD64_LLD_DEFAULT"
    else
        printf '  [warn] ld64.lld not found at %s (required by core-extras/swiftui-extras)\n' "$LD64_LLD_DEFAULT"
    fi

    return $(( ok == 1 ? 0 : 1 ))
}

check_host_tools
if ((CHECK_ONLY == 1)); then
    env_ok=0
    print_status || env_ok=1
    if ((missing_required == 1 || env_ok == 1)); then
        exit 1
    fi
    exit 0
fi

if ((missing_required == 1)); then
    echo "ERROR: install the missing required host tools before running setup." >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$THEOS_DIR/sdks" "$THEOS_DIR/toolchain"

if [[ -f "$THEOS_DIR/makefiles/common.mk" ]]; then
    if [[ -d "$THEOS_DIR/.git" ]]; then
        current_rev=$(git -C "$THEOS_DIR" rev-parse HEAD 2>/dev/null || echo "unknown")
        if [[ "$current_rev" != "$THEOS_REVISION" ]]; then
            echo "WARN: existing Theos at $THEOS_DIR is at $current_rev (pinned: $THEOS_REVISION); leaving untouched."
        else
            echo "[skip] Theos already at pinned revision $THEOS_REVISION"
        fi
    else
        echo "[skip] Theos already present at $THEOS_DIR"
    fi
else
    echo "[install] Cloning Theos ($THEOS_REVISION) into $THEOS_DIR"
    if [[ ! -d "$THEOS_DIR/.git" ]]; then
        git init "$THEOS_DIR"
    fi
    git -C "$THEOS_DIR" fetch --depth=1 https://github.com/theos/theos.git "$THEOS_REVISION"
    git -C "$THEOS_DIR" checkout --detach FETCH_HEAD
    git -C "$THEOS_DIR" submodule update --init --recursive --depth=1
fi

if [[ -d "$THEOS_DIR/sdks/iPhoneOS16.5.sdk" ]]; then
    echo "[skip] iPhoneOS16.5.sdk already present"
elif [[ -n "$SDK_FROM" ]]; then
    [[ -f "$SDK_FROM/SDKSettings.plist" ]] || { echo "ERROR: $SDK_FROM does not look like an iOS SDK (missing SDKSettings.plist)" >&2; exit 2; }
    echo "[install] Copying iPhoneOS16.5.sdk from $SDK_FROM"
    cp -a "$SDK_FROM" "$THEOS_DIR/sdks/iPhoneOS16.5.sdk"
else
    echo "[install] Fetching iPhoneOS16.5.sdk ($SDK_REVISION)"
    sdk_repo="$work/theos-sdks"
    git init "$sdk_repo"
    git -C "$sdk_repo" remote add origin https://github.com/theos/sdks.git
    git -C "$sdk_repo" sparse-checkout set iPhoneOS16.5.sdk
    git -C "$sdk_repo" fetch --depth=1 --filter=blob:none origin "$SDK_REVISION"
    git -C "$sdk_repo" checkout --detach FETCH_HEAD
    mv "$sdk_repo/iPhoneOS16.5.sdk" "$THEOS_DIR/sdks/"
fi

swift_frontend="$THEOS_DIR/toolchain/linux/iphone/bin/swift-frontend"
if [[ -x "$swift_frontend" ]]; then
    echo "[skip] Swift 5.8 toolchain already present"
else
    echo "[install] Downloading Swift 5.8 Linux toolchain"
    archive="$work/swift-5.8-ubuntu20.04.tar.xz"
    curl --retry 3 -fLsS -o "$archive" "$SWIFT_URL"
    printf '%s  %s\n' "$SWIFT_SHA256" "$archive" | sha256sum -c -
    tar -xJf "$archive" -C "$THEOS_DIR/toolchain"
fi

driver_dir="$THEOS_DIR/toolchain/swift/bin"
host_driver="$THEOS_DIR/toolchain/linux/host/bin/swift-driver"
if [[ -x "$host_driver" ]]; then
    mkdir -p "$driver_dir"
    ln -sfn "$host_driver" "$driver_dir/swift"
    ln -sfn "$host_driver" "$driver_dir/swiftc"
else
    echo "ERROR: expected swift-driver at $host_driver" >&2
    exit 1
fi

# On Arch Linux, swift-driver links libncurses.so.6 while the distro ships
# libncursesw.so.6; add a local compat symlink instead of touching /usr/lib.
if ! ldd "$host_driver" 2>/dev/null | grep -q 'libncurses\.so\.6 => /' &&
   ldd "$host_driver" 2>/dev/null | grep -q 'libncurses\.so\.6 => not found' &&
   [[ -e /usr/lib/libncursesw.so.6 ]]; then
    mkdir -p "$THEOS_DIR/compat"
    ln -sfn /usr/lib/libncursesw.so.6 "$THEOS_DIR/compat/libncurses.so.6"
fi

echo
print_status
echo
echo "Build commands:"
echo "  export THEOS=\"$THEOS_DIR\""
echo "  export PATH=\"$driver_dir:\$PATH\""
if [[ -d "$THEOS_DIR/compat" ]]; then
    echo "  export LD_LIBRARY_PATH=\"$THEOS_DIR/compat\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}\""
fi
echo "  make package ARCHS=arm64 OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1 \\"
echo "    _THEOS_TARGET_SWIFT_RESOURCE_DIR=\"$THEOS_DIR/toolchain/linux/iphone/lib/swift\""
