# Kimi Code's CLI (https://github.com/MoonshotAI/kimi-code), Moonshot AI's coding agent: not in nixpkgs. Its release
# binary, x86_64 and arm64 (a Node.js single executable: its JavaScript is in the binary, which stripping would drop),
# its interpreter and libstdc++ patched in. No self-update (the store is read-only): updated by bin/update-pkgs.
{
  fetchurl,
  stdenv,
  lib,
  autoPatchelfHook,
  makeWrapper,
}:

let
  version = "2.11.0";
  assets = {
    x86_64-linux = {
      arch = "x64";
      hash = "sha256-HeJKW+4KqSRZ/3qeAKQQQ89vPhuE5+Yktcfc/YZs77o=";
    };
    aarch64-linux = {
      arch = "arm64";
      hash = "sha256-An09c40nKR+4lV8AMjPpr+sA4dm+pAMAXdykAjNmBnA=";
    };
  };
  asset =
    assets.${stdenv.hostPlatform.system}
      or (throw "kimi-code: unsupported platform ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  pname = "kimi-code";
  inherit version;
  src = fetchurl {
    url = "https://github.com/MoonshotAI/kimi-code/releases/download/%40moonshot-ai/kimi-code%40${version}/kimi-code-linux-${asset.arch}.tar.gz";
    inherit (asset) hash;
  };
  sourceRoot = ".";
  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];
  buildInputs = [ stdenv.cc.cc.lib ]; # libstdc++
  dontStrip = true;
  installPhase = ''
    runHook preInstall
    install -m755 -D kimi $out/libexec/kimi-code/kimi
    makeWrapper $out/libexec/kimi-code/kimi $out/bin/kimi --set KIMI_CODE_NO_AUTO_UPDATE 1
    runHook postInstall
  '';
  meta = {
    description = "Kimi Code's CLI: Moonshot AI's coding agent";
    homepage = "https://www.kimi.com/code/docs/";
    downloadPage = "https://github.com/MoonshotAI/kimi-code/releases";
    license = lib.licenses.mit;
    mainProgram = "kimi";
    platforms = builtins.attrNames assets;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
