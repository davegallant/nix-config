#!/usr/bin/env bash
# Update the version and hashes in home/opencode-native/package.nix.
# Usage: ./update-hashes.sh [VERSION]
#   VERSION  optional, e.g. 0.1.0-preview.10 (without the leading 'cli-rs-v').
#            defaults to the newest cli-rs-v release, prereleases included.
#
# Needs its own updater: releases/latest is the TypeScript opencode, and the
# Rust client ships as prereleases tagged cli-rs-v<version>.

set -euo pipefail

REPO="anomalyco/opencode"
PREFIX="cli-rs-v"
DIR="$(dirname "$0")"
PACKAGE_NIX="$DIR/package.nix"

# shellcheck source=home/lib/update-common.sh
source "$DIR/../lib/update-common.sh"

version="${1:-}"
if [[ -z "$version" ]]; then
  version=$(curl -fsSL "https://api.github.com/repos/${REPO}/releases?per_page=50" |
    jq -er --arg p "$PREFIX" '[.[] | select(.tag_name | startswith($p))][0].tag_name | ltrimstr($p)')
fi

github_release "$REPO" "$PREFIX" "$version"
skip_if_current "$PACKAGE_NIX" "$VERSION"

for triple in aarch64-apple-darwin x86_64-unknown-linux-gnu; do
  asset="opencode-native-${VERSION}-${triple}.tar.gz"
  HASH=$(release_sri "$asset" "https://github.com/${REPO}/releases/download/${PREFIX}${VERSION}/${asset}")
  echo "  ${triple}: ${HASH}"
  sed -i "/-${triple}\";/{n; n; s|hash = \"[^\"]*\";|hash = \"${HASH}\";|}" "$PACKAGE_NIX"
done

set_version "$PACKAGE_NIX" "$VERSION"
echo "updated ${PACKAGE_NIX}"
