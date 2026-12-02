{
  stdenv,
  lib,
  fetchurl,
  autoPatchelfHook,
  alsa-lib,
  libxkbcommon,
  libxcb,
  libGL,
  vulkan-loader,
  wayland,
}:

# Wu (https://github.com/dstrml/wu): a code editor forked from Zed, not in nixpkgs. Its release tarball, x86_64 and
# aarch64: the CLI (bin/wu), which starts the editor next to it (libexec/wu-editor), the desktop file and icons. Its
# bundled libraries (X11's and xkbcommon's, from a Debian-like system) are dropped for nixpkgs' (autoPatchelfHook).
# What the editor loads at runtime instead of linking (Vulkan, Wayland, EGL) is added to its library path.
let
  version = "1.5.0";
  assets = {
    x86_64-linux = {
      arch = "x86_64";
      hash = "sha256-JCb2FnJHLKOtobKgxP7boUw87cthmVQRyLISEEAgjRc=";
    };
    aarch64-linux = {
      arch = "aarch64";
      hash = "sha256-VV06DIyD22RnnQzX2ob8+nAO1BP4FnR0wHlEv/kbXOw=";
    };
  };
  asset =
    assets.${stdenv.hostPlatform.system}
      or (throw "wu: unsupported platform ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  pname = "wu";
  inherit version;
  src = fetchurl {
    url = "https://github.com/dstrml/wu/releases/download/v${version}/wu-linux-${asset.arch}.tar.gz";
    inherit (asset) hash;
  };
  sourceRoot = "wu.app";

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [
    stdenv.cc.cc.lib # libgcc_s
    alsa-lib
    libxkbcommon
    libxcb
  ];
  runtimeDependencies = [
    vulkan-loader
    wayland
    libGL # EGL
    libxkbcommon
  ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r bin libexec share $out/
    install -m644 -D licenses.md $out/share/doc/wu/licenses.md
    runHook postInstall
  '';

  meta = {
    description = "Fast, native code editor and agent workspace (a fork of Zed)";
    homepage = "https://github.com/dstrml/wu";
    license = with lib.licenses; [
      gpl3Plus
      asl20
    ];
    mainProgram = "wu";
    platforms = builtins.attrNames assets;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
