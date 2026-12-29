{
  fetchurl,
  stdenv,
  lib,
}:

# ripstack (https://github.com/Fjordmail/ripstack): a caching ipstack API server, and its client (ripstack lookup,
# ripstack check), the part used here. Its release binaries: static (musl), x86_64 and aarch64. Follows its release
# candidates (bin/update-pkgs: rc).
let
  version = "0.1.0-rc.15";
  assets = {
    x86_64-linux = {
      target = "x86_64-unknown-linux-musl";
      hash = "sha256-AnuAa1j0IJOFFmXNGHD4DoH9lyF68UP/fQ1/SJl2Xxk=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-musl";
      hash = "sha256-G/5IiSEABwJ2/FkFtmSANVyRB37Cy095cZhHWY6hiNk=";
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
