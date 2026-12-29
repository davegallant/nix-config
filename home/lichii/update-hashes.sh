#!/usr/bin/env bash
# Update the version and hash in home/lichii/package.nix.
# Usage: ./update-hashes.sh [VERSION]
#   VERSION  optional, e.g. 817 (without the build- prefix); defaults to latest.

set -euo pipefail

if [[ $# -gt 1 ]]; then
  echo "Usage: $0 [VERSION]" >&2
  exit 1
fi

DIR="$(cd "$(dirname "$0")" && pwd)"
PACKAGE_NIX="$DIR/package.nix"
ASSET="lichii-linux-x86_64-pgo.AppImage"

# shellcheck source=home/lib/update-common.sh
source "$DIR/../lib/update-common.sh"

github_release zortos293/Lichii build- "${1:-}"
skip_if_current "$PACKAGE_NIX" "$VERSION"

URL="https://github.com/zortos293/Lichii/releases/download/build-${VERSION}/${ASSET}"
HASH=$(release_sri "$ASSET" "$URL")

set_version "$PACKAGE_NIX" "$VERSION"
sed -i "s|hash = \"[^\"]*\";|hash = \"${HASH}\";|" "$PACKAGE_NIX"

echo "updated ${PACKAGE_NIX}"
