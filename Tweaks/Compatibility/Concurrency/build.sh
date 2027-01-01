#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
source "$here/toolchain.sh"
destination=${1:?Supply the package staging directory}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

compile_client 16.0 -O -whole-module-optimization -enable-library-evolution -module-name OmniKitConcurrency \
    "$here/"*.swift -o "$work/provider.o"
"$THEOS/toolchain/linux/iphone/bin/clang" -target arm64-apple-ios16.0 -isysroot "$THEOS/sdks/iPhoneOS16.5.sdk" \
    -O2 -c "$here/JobRuntime.c" -o "$work/job_runtime.o"
# The modern stubs declare two availability-guarded weak imports. Check
# all strong imports below against their original iOS 16 providers.
link_client "$work/provider.o" "$work/job_runtime.o" -dylib -install_name @rpath/libOmniKitConcurrency.dylib \
    "$modern_sdk/usr/lib/swift/"libswift{Core,_Concurrency}.tbd \
    "$swift_resources/clang/lib/darwin/libclang_rt.ios.a" \
    -alias '_$s18OmniKitConcurrency0A12TaskExecutorMp' '_$sSchMp' \
    -alias '_$s18OmniKitConcurrency0A12TaskExecutorPScFTb' '_$sSchScFTb' \
    -alias '_$s18OmniKitConcurrency0A12TaskExecutorPAAE09asUnowneddE0AA0agdE0VyF' '_$sSchsE21asUnownedTaskExecutors0bcD0VyF' \
    -alias '_$s18OmniKitConcurrency0A12TaskExecutorP09asUnowneddE0AA0agdE0VyFTq' '_$sSch21asUnownedTaskExecutors0bcD0VyFTq' \
    -alias '_$s18OmniKitConcurrency0A12TaskExecutorP17enqueueUnownedJobyyScJFTq' '_$sSch7enqueueyyScJFTq' \
    -alias '_$s18OmniKitConcurrency0A12TaskExecutorP07enqueueE3JobyySvFTq' '_$sSch7enqueueyys11ExecutorJobVnFTq' \
    -alias '_$s18OmniKitConcurrency0A12TaskExecutorP7enqueueyySvFTq' '_$sSch7enqueueyys3JobVnFTq' \
    -exported_symbols_list "$here/exports.txt" -o "$work/libOmniKitConcurrency.dylib"
llvm-nm -gjU "$work/libOmniKitConcurrency.dylib" | sort > "$work/exports"
diff -u "$here/exports.txt" "$work/exports"
llvm-nm -um "$work/libOmniKitConcurrency.dylib" > "$work/imports"
for lib in libswiftCore libswift_Concurrency; do
    llvm-nm --arch=arm64 -gjU "$THEOS/sdks/iPhoneOS16.5.sdk/usr/lib/swift/$lib.tbd" | sort -u > "$work/legacy"
    awk -v owner="$lib)" '$1 == "(undefined)" && $2 == "external" && $NF == owner {print $3}' \
        "$work/imports" | sort -u > "$work/strong"
    test -s "$work/strong"
    comm -23 "$work/strong" "$work/legacy" > "$work/missing"
    if [[ -s "$work/missing" ]]; then
        echo "Unexpected dependency on a newer $lib" >&2
        cat "$work/missing" >&2
        exit 1
    fi
done
"$OMNIKIT_LDID" -S "$work/libOmniKitConcurrency.dylib"
install -Dm755 "$work/libOmniKitConcurrency.dylib" "$destination/libOmniKitConcurrency.dylib"
