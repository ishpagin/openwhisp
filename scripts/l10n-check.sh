#!/bin/bash
# Lists localizable keys the app uses that ru.lproj/Localizable.strings lacks,
# and translations whose format specifiers differ from their key (a mismatch
# crashes String(format:) at runtime). Exits 1 if there is anything to fix.
#
# Keys come from the compiler itself (-emit-localized-strings), so only real
# LocalizedStringKey / String(localized:) literals count, not every string.
#
# Usage: scripts/l10n-check.sh [--keys]   (--keys prints all source keys, JSON-encoded, and exits)

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT_DIR="$root" # read by generate-build-info.sh
strings="$root/OpenWhisp/Resources/ru.lproj/Localizable.strings"
# Plural keys live only here: Foundation prefers it over .strings for the same key.
plurals="$root/OpenWhisp/Resources/ru.lproj/Localizable.stringsdict"
work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT

# shellcheck source=generate-build-info.sh
source "$root/scripts/generate-build-info.sh"
generate_build_info "$work" >/dev/null
mkdir "$work/out"

# Same file set as the lean dev build (AppPackage symlinks the app sources).
# -typecheck emits no strings files, so this compiles objects into $work.
cd "$work"
# dev-app.sh leaves its own BuildInfo.swift there; ours replaces it.
find -L "$root/AppPackage/Sources/OpenWhispApp" -name '*.swift' ! -name BuildInfo.swift > "$work/files"

# The lean build can't define PARAKEET/WHISPERKIT (their modules live only in the
# main checkout), so views get those blocks switched on by hand to expose their text.
mkdir "$work/views"
while IFS= read -r f; do
    if [[ "$f" == */Views/* ]] && grep -qE '^ *#if (PARAKEET|WHISPERKIT)$' "$f"; then
        copy="$work/views/$(basename "$f")"
        sed -E 's/^( *)#if (PARAKEET|WHISPERKIT)$/\1#if true/' "$f" > "$copy"
        echo "$copy"
    else
        echo "$f"
    fi
done < "$work/files" | tr '\n' '\0' |
    xargs -0 xcrun swiftc -c -j"$(sysctl -n hw.ncpu)" -module-name OpenWhispL10n \
        -suppress-warnings -parse-as-library -swift-version 5 \
        -target "$(uname -m)-apple-macos14" \
        -emit-localized-strings -emit-localized-strings-path "$work/out" \
        "$work/BuildInfo.swift"

# JSON-encoded, one key per line, so multi-line keys compare as one.
jq -c '.tables.Localizable[]?.key' "$work"/out/*.stringsdata | sort -u > "$work/source-keys"

if [[ "${1:-}" == "--keys" ]]; then
    cat "$work/source-keys"
    exit 0
fi

plutil -lint "$strings" >/dev/null
plutil -convert json -o "$work/ru.json" "$strings"

plutil -convert json -o "$work/plurals.json" "$plurals"

jq -c 'keys[]' "$work/ru.json" "$work/plurals.json" | sort -u > "$work/ru-keys"
missing="$(comm -23 "$work/source-keys" "$work/ru-keys")"

specs='[scan("%(?:[0-9]+\\$)?(?:ll|l)?[@dfus]|%\\.[0-9]f") | sub("[0-9]+\\$"; "")] | sort'
bad_format="$(jq -c "to_entries[] | select((.key | $specs) != (.value | $specs)) | .key" "$work/ru.json")"

status=0
if [[ -n "$missing" ]]; then
    echo "Missing from ru.lproj/Localizable.strings ($(wc -l <<< "$missing" | tr -d ' ')):"
    echo "$missing"
    status=1
fi
if [[ -n "$bad_format" ]]; then
    echo "Format specifiers differ from the key:"
    echo "$bad_format"
    status=1
fi
if [[ $status -eq 0 ]]; then
    echo "l10n OK: $(wc -l < "$work/source-keys" | tr -d ' ') keys, all translated."
fi
exit $status
