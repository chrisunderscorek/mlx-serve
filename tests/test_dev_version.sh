#!/bin/bash
# test_dev_version.sh — a build that cuts no release (FAST_DEV, ad-hoc) reports the newest release tag behind HEAD,
# so `mlx-serve --version`, and the plugin kit the app fetches for it, match the source; the plist only without a tag.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
plist="$tmp/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string 26.10.3" "$plist" >/dev/null
fail=0
check() { if [ "$2" = "$3" ]; then :; else echo "FAIL $1: got '$2', want '$3'"; fail=1; fi; }
repo="$tmp/repo"; git init -q "$repo"
c() { git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "$1"; }
c one
check "no tag" "$(bash "$ROOT/scripts/dev-version.sh" "$repo" "$plist")" "26.10.3"
git -C "$repo" tag v26.11.1; c two; git -C "$repo" tag v26.11.2; c three
check "newest release tag behind HEAD" "$(bash "$ROOT/scripts/dev-version.sh" "$repo" "$plist")" "26.11.2"
git -C "$repo" tag v26.11.3-pre-release.1
check "a pre-release tag is not a release" "$(bash "$ROOT/scripts/dev-version.sh" "$repo" "$plist")" "26.11.2"
git -C "$repo" tag not-a-version
check "other tags are ignored" "$(bash "$ROOT/scripts/dev-version.sh" "$repo" "$plist")" "26.11.2"
# Exercise the production Zig resolver without compiling MLX.
zig=${ZIG:-"$ROOT/.zig-toolchain/zig"}
if [[ -z "${ZIG:-}" && ! -x "$zig" ]]; then zig=zig; fi
zig="$(realpath "$(command -v "$zig")")"
mkdir -p "$repo/app"
cp "$ROOT/build/config.zig" "$repo/config.zig"
cp "$plist" "$repo/app/Info.plist"
cat > "$repo/build.zig" <<'ZIG'
const std = @import("std");
pub fn build(b: *std.Build) void {
    const v = @import("config.zig").Version.resolve(b);
    const output = b.addWriteFiles().add("version", b.fmt("{s}\n{s}", .{ v.release, v.display(b) }));
    b.getInstallStep().dependOn(&b.addInstallFile(output, "version").step);
}
ZIG
git -C "$repo" add app/Info.plist build.zig config.zig
c fixture
git -C "$repo" -c protocol.file.allow=always submodule add -q "$repo" dependency
c dependency
cli() { (cd "$1" && shift && "$zig" build "$@" && cat zig-out/version); }
sha="$(git -C "$repo" rev-parse --short=12 HEAD)"
git -C "$repo" tag v26.12.1rc1
git -C "$repo" tag v26.12.1.0
check "app skips non-release tags at HEAD" "$(bash "$ROOT/scripts/dev-version.sh" "$repo" "$plist")" "26.11.2"
check "CLI at a commit past a release" "$(cli "$repo")" "$(printf '26.11.2\n26.11.2 (source %s)' "$sha")"
echo '// build-mlx.sh patches tracked dependency sources' >> "$repo/dependency/build.zig"
check "staged dependency sources keep the checkout revision" "$(cli "$repo")" "$(printf '26.11.2\n26.11.2 (source %s)' "$sha")"
git -C "$repo/dependency" -c user.name=t -c user.email=t@t commit -qam "another pin"
check "changed dependency pin" "$(cli "$repo")" "$(printf '26.11.2\n26.11.2 (source %s-dirty)' "$sha")"
git -C "$repo" submodule update -q --checkout dependency
echo '// local edit' >> "$repo/build.zig"
check "CLI rebuilt from a dirty tree" "$(cli "$repo")" "$(printf '26.11.2\n26.11.2 (source %s-dirty)' "$sha")"
check "explicit release stamp" "$(cli "$repo" -Dversion=26.12.1)" $'26.12.1\n26.12.1'
git -C "$repo" tag -d v26.11.2 v26.11.1 >/dev/null
check "no reachable release" "$(cli "$repo")" "$(printf '26.10.3\n26.10.3 (source %s-dirty)' "$sha")"
git -C "$repo" tag v26.12.2
mkdir "$repo/archive"
git -C "$repo" archive HEAD | tar -x -C "$repo/archive"
check "source archive" "$(cli "$repo/archive")" $'26.10.3\n26.10.3 (source)'
check "archived app inside another checkout" "$(bash "$ROOT/scripts/dev-version.sh" "$repo/archive" "$plist")" "26.10.3"
if [[ $# -gt 0 ]]; then
    output=$("$1" --version)
    release=$(bash "$ROOT/scripts/dev-version.sh" "$ROOT" "$ROOT/app/Info.plist")
    rev=$(git -C "$ROOT" rev-parse --short=12 HEAD)
    case "${output%%$'\n'*}" in
        "mlx-serve $release (source $rev)"*|"mlx-serve $release (source $rev-dirty)"*) ;;
        *) echo "FAIL built CLI: ${output%%$'\n'*}"; fail=1 ;;
    esac
fi
exit $fail
