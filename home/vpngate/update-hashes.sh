#!/usr/bin/env bash
# Update the version and hashes in home/vpngate/package.nix.
# Usage: ./update-hashes.sh [VERSION]
#   VERSION  optional, e.g. 0.8.0 (without the leading 'v'); defaults to latest.
#   FORCE=1  refetch hashes even when already at VERSION.

set -euo pipefail

if [[ $# -gt 1 ]]; then
  echo "Usage: $0 [VERSION]" >&2
  exit 1
fi

DIR="$(cd "$(dirname "$0")" && pwd)"
PACKAGE_NIX="$DIR/package.nix"

# shellcheck source=home/lib/update-common.sh
source "$DIR/../lib/update-common.sh"

github_release davegallant/vpngate v "${1:-}"
skip_if_current "$PACKAGE_NIX" "$VERSION"
set_version "$PACKAGE_NIX" "$VERSION"

# Build one attribute with the repo's nixpkgs and return the hash nix reports
# when it does not match the placeholder in package.nix.
got_hash() {
  local attr="$1" out
  out=$(REPO_ROOT="$REPO_ROOT" PKG_NIX="$PACKAGE_NIX" nix build --no-link --impure --expr "
    let
      flake = builtins.getFlake (\"path:\" + builtins.getEnv \"REPO_ROOT\");
      pkgs = flake.inputs.nixpkgs.legacyPackages.\${builtins.currentSystem};
      pkg = pkgs.callPackage (/. + builtins.getEnv \"PKG_NIX\") { };
    in pkg.${attr}" 2>&1 || true)
  sed -n 's/^ *got: *//p' <<<"$out" | head -1
}

REPO_ROOT="$(git -C "$DIR" rev-parse --show-toplevel)"

# the source hash is the only `hash =` line; vendorHash is matched separately
sed -i 's|^\( *\)hash = "[^"]*";|\1hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";|' "$PACKAGE_NIX"

echo "computing source hash..."
SRC_HASH=$(got_hash src)
[[ -n "$SRC_HASH" ]] || { echo "no source hash in nix build output" >&2; exit 1; }
sed -i "s|^\( *\)hash = \"[^\"]*\";|\1hash = \"${SRC_HASH}\";|" "$PACKAGE_NIX"
echo "  src: ${SRC_HASH}"

echo "computing vendor hash..."
VENDOR_HASH=$(got_hash goModules)
[[ -n "$VENDOR_HASH" ]] || { echo "no vendor hash in nix build output" >&2; exit 1; }
sed -i "s|vendorHash = \"[^\"]*\";|vendorHash = \"${VENDOR_HASH}\";|" "$PACKAGE_NIX"
echo "  vendorHash: ${VENDOR_HASH}"

echo "updated ${PACKAGE_NIX}"
