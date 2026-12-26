#!/bin/bash
set -euo pipefail
gh=${1:-gh}
repo=chrisunderscorek/mlx-serve
tag=chris-26.12.6-20261226.1
revision=1690298a660f308dc7c4262dea7f2389138863f6
archive=mlx-serve-chris-26.12.6-chris.20261226.1-arm64.tar.gz
notes=github-release/release-notes.md
title='MLX-Serve CLI 26.12.6 · chris.20261226.1 (Apple Silicon preview)'
assets=("$archive" github-release/mlx-serve-chris.rb github-release/SHA256SUMS)

# Verify the exact release files before logging in or changing anything on GitHub.
sed 's|  mlx-serve-chris.rb$|  github-release/mlx-serve-chris.rb|' github-release/SHA256SUMS | shasum -a 256 -c -
release() { "$gh" release "$1" "$tag" --repo "$repo" "${@:2}"; }
if ! release view --json id > /dev/null 2>&1; then
    release create --verify-tag --prerelease --draft --latest=false --title "$title" --notes-file "$notes"
fi
state=$(release view --json name,isDraft,isPrerelease --jq '[.name,.isDraft,.isPrerelease] | @tsv')
if [[ "$state" != "$title"$'\ttrue\ttrue' && "$state" != "$title"$'\tfalse\ttrue' ]]; then
    echo 'The release already exists with different settings. Check it on GitHub.' >&2
    exit 1
fi
draft=false
[[ "$state" == "$title"$'\ttrue\ttrue' ]] && draft=true
remote_names=$(release view --json assets --jq '.assets[].name')
if [[ "$draft" == true ]]; then
    for asset in "${assets[@]}"; do
        if ! grep -Fxq "${asset##*/}" <<< "$remote_names"; then
            release upload "$asset"
        fi
    done
fi
expected=$(printf '%s\n' "${assets[@]##*/}" | LC_ALL=C sort)
actual=$(release view --json assets --jq '.assets[].name' | LC_ALL=C sort)
[[ "$actual" == "$expected" ]] || { echo 'Unexpected release file list.' >&2; exit 1; }
verify_dir=$(mktemp -d)
trap 'rm -f "$verify_dir/$archive" "$verify_dir/mlx-serve-chris.rb" "$verify_dir/SHA256SUMS"; rmdir "$verify_dir"' EXIT
release download --dir "$verify_dir"
for asset in "${assets[@]}"; do
    cmp "$asset" "$verify_dir/${asset##*/}"
done
if [[ "$draft" == true ]]; then
    release edit --draft=false --prerelease --latest=false --verify-tag --notes-file "$notes"
fi
release view --json url,isDraft,isPrerelease --jq 'if .isDraft or (.isPrerelease | not) then error("Unexpected release status") else .url end'
