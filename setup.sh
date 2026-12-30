#!/usr/bin/env bash
set -euo pipefail

repository="mirkobrombin/foundation-lang"
requested="${SETUP_FOUNDATION_VERSION:-1.x}"
base="${SETUP_FOUNDATION_BASE:-https://github.com/$repository/releases/download}"

fail() {
    echo "::error::$1"
    exit 1
}

case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) platform="linux-x86_64" ;;
    Linux-aarch64) platform="linux-aarch64" ;;
    Darwin-arm64) platform="macos-aarch64" ;;
    Darwin-x86_64) platform="macos-x86_64" ;;
    *) fail "Foundation publishes no SDK for $(uname -s) $(uname -m)" ;;
esac

if [[ "$requested" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    version="$requested"
else
    if [[ "$requested" == latest ]]; then
        prefix=""
    elif [[ "$requested" =~ ^([0-9]+\.)+x$ ]]; then
        prefix="${requested%x}"
    else
        fail "foundation-version must be an exact version, a release line such as 1.x, or latest"
    fi
    headers=(-H "Accept: application/vnd.github+json")
    if [[ -n "${SETUP_FOUNDATION_TOKEN:-}" ]]; then
        headers+=(-H "Authorization: Bearer $SETUP_FOUNDATION_TOKEN")
    fi
    releases="$(curl -fsSL --retry 3 "${headers[@]}" \
        "https://api.github.com/repos/$repository/releases?per_page=100")" ||
        fail "cannot list Foundation releases"
    version="$(jq -r --arg prefix "$prefix" '
        [.[] | select((.draft or .prerelease) | not) | .tag_name | ltrimstr("v")
             | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$")) | select(startswith($prefix))]
        | sort_by(split(".") | map(tonumber)) | last // empty' <<<"$releases")"
    [[ -n "$version" ]] || fail "no Foundation release matches $requested"
fi

archive="foundation-$version-$platform.tar.gz"
root="${RUNNER_TOOL_CACHE:?}/foundation/$version/$platform"
cache_hit=true

if [[ ! -x "$root/bin/foundationc" ]]; then
    cache_hit=false
    work="$(mktemp -d "${RUNNER_TEMP:?}/foundation.XXXXXX")"
    trap 'rm -rf "$work"' EXIT
    curl -fsSL --retry 3 -o "$work/$archive" "$base/v$version/$archive" ||
        fail "cannot download $archive"
    curl -fsSL --retry 3 -o "$work/$archive.sha256" "$base/v$version/$archive.sha256" ||
        fail "cannot download $archive.sha256"
    if command -v sha256sum >/dev/null; then
        (cd "$work" && sha256sum -c "$archive.sha256" >/dev/null) ||
            fail "$archive does not match its SHA-256 file"
    else
        (cd "$work" && shasum -a 256 -c "$archive.sha256" >/dev/null) ||
            fail "$archive does not match its SHA-256 file"
    fi
    tar -xzf "$work/$archive" -C "$work"
    mkdir -p "$(dirname "$root")"
    mv "$work/foundation-$version-$platform" "$root"
fi

installed="$("$root/bin/foundationc" version)"
[[ "$installed" == "foundationc $version" ]] ||
    fail "installed SDK reports '$installed' instead of $version"

echo "$root/bin" >>"$GITHUB_PATH"
echo "FOUNDATION_SDK_ROOT=$root" >>"$GITHUB_ENV"
{
    echo "foundation-version=$version"
    echo "foundation-root=$root"
    echo "cache-hit=$cache_hit"
} >>"$GITHUB_OUTPUT"
echo "Installed $installed from $archive"
