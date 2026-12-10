{
  lib,
  buildGo126Module,
  fetchFromGitHub,
}:
let
  version = "0.8.0";
in
buildGo126Module {
  pname = "vpngate";
  inherit version;

  src = fetchFromGitHub {
    owner = "davegallant";
    repo = "vpngate";
    rev = "v${version}";
    hash = "sha256-VwELBf0gLYYSNmeJlahVALFZEmTf++/DiZscZZFYysY=";
  };

  vendorHash = "sha256-1pzTnmEqrGm2kJsk7kw2eylLsDWbmuz0pCOnjKDpN9M=";

  env.CGO_ENABLED = 0;
  doCheck = false;

  meta = {
    description = "VPN server connector";
    homepage = "https://github.com/davegallant/vpngate";
    license = lib.licenses.mit;
    mainProgram = "vpngate";
  };
}
