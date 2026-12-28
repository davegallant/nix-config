# Lichii is not in nixpkgs and ships only as a prebuilt AppImage, so wrap the
# official PGO build declaratively. Without this, the binary lives outside Nix
# and a rebuild leaves nothing to restore it from (config/data in ~/.config and
# ~/.local/share survive either way). Bump `version` to the release tag number
# and update `hash` from the new AppImage when upgrading.
{
  appimageTools,
  fetchurl,
  lib,
}:
let
  pname = "lichii";
  version = "817";
  src = fetchurl {
    url = "https://github.com/zortos293/Lichii/releases/download/build-${version}/lichii-linux-x86_64-pgo.AppImage";
    hash = "sha256-+OcOErX8TL7oOAoGvz5c48EQNu8npK4F28C/xkI3uC8=";
  };
  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraPkgs = pkgs: with pkgs; [ vulkan-loader ];

  # wrapType2 installs only the binary; pull the launcher entry and icon
  # out of the AppImage so KDE can find it.
  extraInstallCommands = ''
    install -Dm444 ${contents}/io.github.zortos293.lichii.desktop -t $out/share/applications
    install -Dm444 ${contents}/usr/share/icons/hicolor/256x256/apps/io.github.zortos293.lichii.png -t $out/share/icons/hicolor/256x256/apps
    substituteInPlace $out/share/applications/io.github.zortos293.lichii.desktop \
      --replace-fail 'TryExec=lichii' "TryExec=$out/bin/lichii" \
      --replace-fail 'Exec=lichii' "Exec=$out/bin/lichii"
  '';

  meta = {
    description = "Experimental Nintendo Switch and Switch 2 emulator";
    homepage = "https://github.com/zortos293/Lichii";
    license = lib.licenses.gpl3Plus;
    mainProgram = "lichii";
    platforms = [ "x86_64-linux" ];
  };
}
