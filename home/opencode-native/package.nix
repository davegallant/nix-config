{
  lib,
  callPackage,
}:
let
  version = "0.1.0-preview.10";

  assets = {
    x86_64-linux = rec {
      name = "opencode-native-${version}-x86_64-unknown-linux-gnu";
      url = "https://github.com/anomalyco/opencode/releases/download/cli-rs-v${version}/${name}.tar.gz";
      hash = "sha256-y8Gyhp0fmPuNt5ZEjXcbBYVtir3t7svFRe00PXwM8oQ=";
    };
    aarch64-darwin = rec {
      name = "opencode-native-${version}-aarch64-apple-darwin";
      url = "https://github.com/anomalyco/opencode/releases/download/cli-rs-v${version}/${name}.tar.gz";
      hash = "sha256-c0olSdg5VkaQe+ZPbHhBO3V4Ul2B0P8sbQbGzTOYQrM=";
    };
  };
in
callPackage ../lib/mk-prebuilt-binary.nix {
  pname = "opencode-native";
  inherit version assets;
  sourceRoot = asset: asset.name;

  # The client runs the opencode server beside its resolved path, so the
  # release folder stays whole and only the client is linked into bin.
  installPhase = ''
    mkdir -p $out/lib/opencode-native $out/bin
    cp -r . $out/lib/opencode-native/
    ln -s $out/lib/opencode-native/opencode-native $out/bin/opencode-native
  '';

  meta = {
    description = "Rust terminal client for OpenCode (preview)";
    homepage = "https://github.com/anomalyco/opencode";
    license = lib.licenses.mit;
    mainProgram = "opencode-native";
  };
}
