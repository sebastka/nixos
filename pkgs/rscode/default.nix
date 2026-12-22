# RSCode (https://github.com/rokartur/rscode): VS Code rebuilt in Rust, not in nixpkgs. A native GTK/WebKitGTK app (not
# Electron), its extensions run by a bundled Bun. Its release tarball, x86_64 and arm64, patched to run from the store
# (autoPatchelfHook); its window wrapped for GTK and WebKit (GSettings schemas, GIO modules: TLS).
{
  stdenv,
  lib,
  fetchurl,
  autoPatchelfHook,
  wrapGAppsHook3,
  gtk3,
  webkitgtk_4_1,
  cairo,
  glib,
  glib-networking,
  openssl,
  libxkbcommon,
  libxcb,
  sqlite,
}:

let
  version = "1.151.0.5";
  assets = {
    x86_64-linux = {
      arch = "x64";
      hash = "sha256-+OLbg0r/c0Nv2nEWpTtcMIuAMQAE/lPcomkkTOGHOkM=";
    };
    aarch64-linux = {
      arch = "arm64";
      hash = "sha256-Fwourr1lBJ7kK900hAp57WyvKPAIbodXcTnVUylRCJ4=";
    };
  };
  asset =
    assets.${stdenv.hostPlatform.system}
      or (throw "rscode: unsupported platform ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  pname = "rscode";
  inherit version;
  src = fetchurl {
    url = "https://github.com/rokartur/rscode/releases/download/v${version}/RSCode-${version}-linux-${asset.arch}.tar.gz";
    inherit (asset) hash;
  };
  sourceRoot = "RSCode-linux-${asset.arch}";

  nativeBuildInputs = [
    autoPatchelfHook
    wrapGAppsHook3
  ];
  buildInputs = [
    gtk3
    webkitgtk_4_1
    cairo
    glib
    glib-networking
    openssl
    libxkbcommon
    libxcb
    sqlite
    stdenv.cc.cc.lib # libstdc++ and libgcc_s: its Node addons (spdlog, kerberos)
  ];

  # Its launcher (bin/rscode, VS Code's) finds the app next to itself, through the link in bin/: the window binary is
  # wrapped where it is (postFixup), not linked into $out/bin
  dontWrapGApps = true;
  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib/rscode $out/bin
    cp -r . $out/lib/rscode
    ln -s $out/lib/rscode/bin/rscode $out/bin/rscode
    install -Dm644 com.rokartur.rscode.desktop -t $out/share/applications
    install -Dm644 rscode.png $out/share/pixmaps/rscode.png
    runHook postInstall
  '';
  # Its webviews (extensions' panels) are drawn in offscreen GTK windows, which can't have a GL context: WebKit's DMA-BUF
  # renderer then aborts the whole app on Wayland ("GDK is not able to create a GL context",
  # https://github.com/rokartur/rscode/issues/494). Its frames through shared memory instead: no abort, and they draw
  # (WEBKIT_DISABLE_DMABUF_RENDERER avoids the abort too, but leaves them blank). Remove once RSCode sets it itself.
  preFixup = ''
    gappsWrapperArgs+=(--set-default WEBKIT_DMABUF_RENDERER_FORCE_SHM 1)
  '';
  postFixup = ''
    wrapGApp $out/lib/rscode/rscode
  '';

  meta = {
    description = "Visual Studio Code, rebuilt in Rust";
    homepage = "https://rscode.app";
    downloadPage = "https://github.com/rokartur/rscode/releases";
    license = lib.licenses.asl20;
    mainProgram = "rscode";
    platforms = builtins.attrNames assets;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
