# Shared host source-link output preflight. The output is caller-owned but must
# be a new or empty directory, outside the source checkout. Never reuse logs or
# compiler outputs from prior runs. No device or package operations.
prepare_source_link_output() {
    local requested=$1 repo=$2 parent candidate out first_entry
    parent=$(realpath -m -- "$(dirname -- "$requested")") || return 2
    candidate="$parent/$(basename -- "$requested")"
    if [[ -L "$candidate" ]]; then
        echo 'Output directory must not be a symlink' >&2
        return 2
    fi
    out=$(realpath -m -- "$candidate") || return 2
    case "$out/" in
        "$repo/"*) echo 'Output directory must be outside checkout' >&2; return 2 ;;
    esac
    if [[ -e "$out" ]]; then
        if [[ ! -d "$out" ]]; then
            echo 'Output must be a new or empty directory' >&2
            return 2
        fi
        first_entry=$(find "$out" -mindepth 1 -maxdepth 1 -print -quit) || return 2
        if [[ -n "$first_entry" ]]; then
            echo 'Output directory must be empty; retain prior artifacts and use a new directory' >&2
            return 2
        fi
    else
        mkdir -p -- "$(dirname -- "$out")" || return 2
        mkdir -- "$out" || return 2
    fi
    printf '%s\n' "$out"
}
