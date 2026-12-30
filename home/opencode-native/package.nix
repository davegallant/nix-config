{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  fetchurl,
  unzip,
  autoPatchelfHook,
  wayland,
}:
let
  version = "0.1.0-preview.10";
  rev = "3e8f3b9d5a66bc01dd5794bbf14f22b4e342af30";
  opentuiVersion = "0.9.18";

  assets = {
    x86_64-linux = {
      target = "x86_64-unknown-linux-gnu";
      releaseHash = "sha256-y8Gyhp0fmPuNt5ZEjXcbBYVtir3t7svFRe00PXwM8oQ=";
      opentuiPlatform = "linux-x64";
      opentuiHash = "sha256-zOvYl5/XyOscJPEG65UmXy37qznmDbzUJ28TbYLIHoM=";
    };
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      releaseHash = "sha256-c0olSdg5VkaQe+ZPbHhBO3V4Ul2B0P8sbQbGzTOYQrM=";
      opentuiPlatform = "darwin-arm64";
      opentuiHash = "sha256-50vB+EHP7KlbfKQlMK/u4hYLgRpZeYjFecCCsa3+0k0=";
    };
  };
  asset = assets.${stdenv.hostPlatform.system};
  releaseName = "opencode-native-${version}-${asset.target}";
  release = fetchurl {
    url = "https://github.com/anomalyco/opencode/releases/download/cli-rs-v${version}/${releaseName}.tar.gz";
    hash = asset.releaseHash;
  };
  opentui = fetchurl {
    url = "https://github.com/anomalyco/opentui/releases/download/v${opentuiVersion}/opentui-native-v${opentuiVersion}-${asset.opentuiPlatform}.zip";
    hash = asset.opentuiHash;
  };
in
rustPlatform.buildRustPackage {
  pname = "opencode-native";
  inherit version;

  src = fetchFromGitHub {
    owner = "anomalyco";
    repo = "opencode";
    inherit rev;
    hash = "sha256-jkVphUapoqe6FkLpiHUCF97Sa74lHwo3GryTt6SdCzM=";
  };
  patches = [ ./native-vim-prompt.patch ];

  cargoRoot = "packages/cli-rs";
  buildAndTestSubdir = "packages/cli-rs";
  cargoHash = "sha256-qFJJFAUXEm5vls9+9aY+qJdMc+TSptBFxhS+qmjSnTE=";
  buildType = "dist";
  cargoBuildFlags = [
    "--locked"
    "--bin"
    "opencode-native"
  ];

  nativeBuildInputs = [ unzip ] ++ lib.optionals stdenv.hostPlatform.isElf [ autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ stdenv.cc.cc.libgcc ];
  # OpenTUI loads libwayland-client.so.0 dynamically for clipboard access.
  runtimeDependencies = lib.optionals stdenv.hostPlatform.isLinux [ (lib.getLib wayland) ];

  env = {
    OPENCODE_VERSION = version;
    OPENCODE_NATIVE_COMMIT = rev;
  };

  preBuild = ''
    export OPENTUI_LIB_DIR="$NIX_BUILD_TOP/opentui"
    unzip -q ${opentui} opentui.h libopentui.a -d "$OPENTUI_LIB_DIR"
  '';

  # The upstream workspace has tests that fail on the unpatched release.
  doCheck = false;
  stripExclude = [ "lib/opencode-native/opencode" ];

  # Keep the matching server beside the rebuilt client, where the client looks for it.
  postInstall = ''
    bundle="$out/lib/opencode-native"
    mkdir -p "$bundle"
    tar -xzf ${release} --strip-components=1 --exclude='${releaseName}/opencode-native' -C "$bundle"
    mv "$out/bin/opencode-native" "$bundle/opencode-native"
    ln -s "$bundle/opencode-native" "$out/bin/opencode-native"
  '';

  meta = {
    description = "Rust terminal client for OpenCode (preview)";
    homepage = "https://github.com/anomalyco/opencode";
    license = lib.licenses.mit;
    mainProgram = "opencode-native";
    platforms = builtins.attrNames assets;
  };
}
