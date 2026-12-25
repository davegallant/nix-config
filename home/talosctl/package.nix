# Temporary: the homelab Talos cluster runs 1.15 and talosctl must match its minor, but
# nixpkgs is still on 1.14. Once nixpkgs-unstable has >= 1.15, delete this file and use
# `unstable.talosctl` in hosts/hephaestus.nix and hosts/helios.nix again.
{
  fetchFromGitHub,
  talosctl,
}:
talosctl.overrideAttrs (_: {
  version = "1.15.0";
  src = fetchFromGitHub {
    owner = "siderolabs";
    repo = "talos";
    tag = "v1.15.0";
    hash = "sha256-G9HIAmOdBcVM8lU8ip0MLQK/3NeYfnRmsn5N7FyTYk8=";
  };
  vendorHash = "sha256-B/6ELxuxdogpn6hlQEjmUIRKToH08QDXV+X3dLGY1wY=";
})
