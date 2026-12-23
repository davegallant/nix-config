{
  lib,
  stdenv,
  fetchurl,
}:
let
  version = "1.4.0";
in
stdenv.mkDerivation {
  pname = "unity-cli";
  inherit version;

  src = fetchurl {
    url = "https://public-cdn.cloud.unity3d.com/hub/prod/cli/${version}/unity-linux-x64";
    hash = "sha256-GZmvQIPJsibl19VePBHkUy9IeCcVFs4DP9+HbAQkfZE=";
  };

  dontUnpack = true;

  installPhase = ''
    install -Dm755 $src $out/bin/unity
  '';

  meta = {
    description = "Command-line interface for Unity";
    homepage = "https://docs.unity.com/en-us/unity-cli";
    license = lib.licenses.unfree;
    mainProgram = "unity";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = lib.sourceTypes.binaryNativeCode;
  };
}
