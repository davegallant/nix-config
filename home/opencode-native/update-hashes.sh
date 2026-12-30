#!/usr/bin/env bash
# Refresh the companion release archive hashes for the pinned native client.
# Usage: ./update-hashes.sh [VERSION]
#   VERSION defaults to the pinned version. Use FORCE=1 to refresh its hashes.

set -euo pipefail

REPO="anomalyco/opencode"
PREFIX="cli-rs-v"
DIR="$(dirname "$0")"
PACKAGE_NIX="$DIR/package.nix"

# shellcheck source=home/lib/update-common.sh
source "$DIR/../lib/update-common.sh"

pinned=$(current_version "$PACKAGE_NIX")
version="${1:-$pinned}"
if [[ "$version" != "$pinned" ]]; then
  echo "opencode-native is pinned to $pinned; rebase the Vim patch and update the source, Cargo and OpenTUI pins first." >&2
  exit 1
fi

skip_if_current "$PACKAGE_NIX" "$version"
github_release "$REPO" "$PREFIX" "$version"

for triple in aarch64-apple-darwin x86_64-unknown-linux-gnu; do
  asset="opencode-native-${VERSION}-${triple}.tar.gz"
  HASH=$(release_sri "$asset" "https://github.com/${REPO}/releases/download/${PREFIX}${VERSION}/${asset}")
  echo "  ${triple}: ${HASH}"
  sed -i "/target = \"${triple}\";/{n; s|releaseHash = \"[^\"]*\";|releaseHash = \"${HASH}\";|}" "$PACKAGE_NIX"
done

echo "updated ${PACKAGE_NIX}"
