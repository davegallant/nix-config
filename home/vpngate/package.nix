{
  lib,
  buildGo126Module,
  fetchFromGitHub,
}:
let
  version = "0.9.1";
in
buildGo126Module {
  pname = "vpngate";
  inherit version;

  src = fetchFromGitHub {
    owner = "davegallant";
    repo = "vpngate";
    rev = "v${version}";
    hash = "sha256-2ckvuHWxHSSfXNu3dcpsp8VcRNQ4G7UNwTdd+JOVx54=";
  };

  vendorHash = "sha256-CWaeQt0Il15dX0D4c43unqp+mCEEifaT8hA3MxGaado=";

  env.CGO_ENABLED = 0;
  doCheck = false;

  meta = {
    description = "VPN server connector";
    homepage = "https://github.com/davegallant/vpngate";
    license = lib.licenses.mit;
    mainProgram = "vpngate";
  };
}
