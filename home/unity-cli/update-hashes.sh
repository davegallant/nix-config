#!/usr/bin/env bash
# Update the version and hash in home/unity-cli/package.nix.
# Usage: ./update-hashes.sh [VERSION]
#   VERSION  optional, e.g. 1.4.0; defaults to the latest stable release.

set -euo pipefail

if [[ $# -gt 1 ]]; then
  echo "Usage: $0 [VERSION]" >&2
  exit 1
fi

DIR="$(dirname "$0")"
PACKAGE_NIX="$DIR/package.nix"
CDN="https://public-cdn.cloud.unity3d.com/hub/prod/cli"
ASSET="unity-linux-x64"

# shellcheck source=home/lib/update-common.sh
source "$DIR/../lib/update-common.sh"

VERSION="${1:-$(curl -fsSL "$CDN/latest.json" | jq -er .version)}"
echo "version: ${VERSION}"
skip_if_current "$PACKAGE_NIX" "$VERSION"

DIGEST=$(curl -fsSL "$CDN/$VERSION/SHA256SUMS" | awk -v asset="$ASSET" '$2 == asset { print $1 }')
[[ "$DIGEST" =~ ^[0-9a-f]{64}$ ]] || { echo "no sha256 for $ASSET $VERSION" >&2; exit 1; }
HASH=$(nix hash convert --hash-algo sha256 --to sri "$DIGEST")

set_version "$PACKAGE_NIX" "$VERSION"
sed -i "s|hash = \"[^\"]*\";|hash = \"${HASH}\";|" "$PACKAGE_NIX"

echo "updated ${PACKAGE_NIX}"
