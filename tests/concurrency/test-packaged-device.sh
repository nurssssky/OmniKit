#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
source "$here/../../Tweaks/Compatibility/Concurrency/toolchain.sh"
package=${1:?Supply the experimental package}
tablet=${2:-root@192.168.0.190}
ssh_opts=(-o BatchMode=yes -o ConnectTimeout=6)
[[ -f "$HOME/.ssh/ipad" ]] && ssh_opts+=(-i "$HOME/.ssh/ipad")
work=$(mktemp -d)
remote=
cleanup() {
    if [[ $remote =~ ^/var/jb/tmp/omnikit-continuation\.[a-zA-Z0-9]{6}$ ]]; then
        ssh "${ssh_opts[@]}" "$tablet" "rm -r '$remote'" || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT

dpkg-deb -x "$package" "$work/package"
cp "$work/package/var/jb/Library/OmniKit/"libOmniKit{Concurrency,SwiftMetadata}.dylib "$work/"
for name in CheckedContinuationClient StreamClient GroupClient; do
    compile_client 18.0 -Onone "$here/$name.swift" -o "$work/$name.o"
    link_client "$work/$name.o" "$work/libOmniKitConcurrency.dylib" \
        "$work/libOmniKitSwiftMetadata.dylib" "$swift_resources/clang/lib/darwin/libclang_rt.ios.a" \
        -lobjc -lswiftDispatch -rpath @executable_path -o "$work/$name"
    llvm-nm -um "$work/$name" >> "$work/imports"
    "$OMNIKIT_LDID" -S "$work/$name"
done
awk '/\(undefined\) external .* \(from libOmniKitConcurrency\)/ {print $3}' \
    "$work/imports" | sort -u > "$work/bindings"
for sym in \
    '_$sScJyScJs11ExecutorJobVncfC' \
    '_$ss11ExecutorJobVyABScJcfC' \
    '_$ss26withTaskExecutorPreference_9isolation9operationxSch_pSg_ScA_pSgYixyYaq_YKXEtYaq_YKs5ErrorR_r0_lF'; do
    grep -Fxq "$sym" "$work/bindings" || { echo "Missing binding: $sym" >&2; exit 1; }
done

[[ $(ssh "${ssh_opts[@]}" "$tablet" 'uname -m') == iPad6,4 ]]
remote=$(ssh "${ssh_opts[@]}" "$tablet" 'mktemp -d /var/jb/tmp/omnikit-continuation.XXXXXX')
[[ $remote =~ ^/var/jb/tmp/omnikit-continuation\.[a-zA-Z0-9]{6}$ ]]
scp -q "${ssh_opts[@]}" "$work/"{CheckedContinuationClient,StreamClient,GroupClient} \
    "$work/"libOmniKit{Concurrency,SwiftMetadata}.dylib "$tablet:$remote/"
output=$(ssh "${ssh_opts[@]}" "$tablet" "sh -s '$remote'" <<'DEVICE'
set -eu
cd "$1"
uname -m
run="timeout 15 ./CheckedContinuationClient && timeout 15 ./StreamClient && timeout 15 ./GroupClient && echo CONCURRENCY_COMPLETE"
if [ "$(id -u)" = 0 ]; then
    chmod 755 "$1"
    exec su mobile -c "cd '$1' && $run"
fi
exec sh -c "$run"
DEVICE
)
printf '%s\n' "$output"
grep -Fxq 'CHECKED_CONTINUATION_PASS immediate=42 actor=1,2' <<< "$output"
grep -Fxq 'STREAM_PASS dropped=1 sum=42 finish=nil' <<< "$output"
grep -Fxq 'THROWING_STREAM_PASS value=held error=7 finish=nil' <<< "$output"
grep -Fxq 'GROUP_PASS sum=42 drained=true childError=9' <<< "$output"
grep -Fxq 'THROWING_CONTINUATION_PASS value=17 error=2' <<< "$output"
grep -Fxq 'CANCELLATION_PASS pending=1 active=1' <<< "$output"
grep -Fxq 'START_ON_MAIN_ACTOR_PASS plain=21 throwing=42' <<< "$output"
grep -Fxq 'DISCARDING_GROUP_PASS result=77 cancelled=true error=5' <<< "$output"
grep -Fxq 'TASK_EXECUTOR_PASS pref=99 error=3 jobRoundTrip=ok' <<< "$output"
[[ $(tail -n1 <<< "$output") == CONCURRENCY_COMPLETE ]]
