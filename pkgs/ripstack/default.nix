{
  fetchurl,
  stdenv,
  lib,
}:

# ripstack (https://github.com/Fjordmail/ripstack): a caching ipstack API server, and its client (ripstack lookup,
# ripstack check), the part used here. Its release binaries: static (musl), x86_64 and aarch64. Follows its release
# candidates (bin/update-pkgs: rc).
let
  version = "0.1.0-rc.18";
  assets = {
    x86_64-linux = {
      target = "x86_64-unknown-linux-musl";
      hash = "sha256-2jaAZykOWMKd8jAIhR5fd5/geU83Mi034eSmVdPdCE0=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-musl";
      hash = "sha256-5wjBcS5x7REoLte7XzVzp91PhsAAqFzcN7kbPpFIGEk=";
    };
  };
  asset =
    assets.${stdenv.hostPlatform.system}
      or (throw "ripstack: unsupported platform ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  pname = "ripstack";
  inherit version;
  src = fetchurl {
    url = "https://github.com/Fjordmail/ripstack/releases/download/v${version}/ripstack-${asset.target}.tar.gz";
    inherit (asset) hash;
  };
  installPhase = ''
    runHook preInstall
    install -m755 -D ripstack $out/bin/ripstack
    install -m644 -D LICENSE $out/share/licenses/ripstack/LICENSE
    runHook postInstall
  '';
  meta = {
    description = "Caching, drop-in replacement for the ipstack API, and its client";
    homepage = "https://github.com/Fjordmail/ripstack";
    license = lib.licenses.mit;
    mainProgram = "ripstack";
    platforms = builtins.attrNames assets;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
