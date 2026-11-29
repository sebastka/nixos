# Kwi (https://invent.kde.org/utilities/kwi): KDE's new terminal emulator, GPU-rendered (Qt Quick), on Ghostty's
# terminal library, not in nixpkgs yet. Its release tarball, built as nixpkgs builds KDE apps outside the KDE release
# sets (as Haruna), on the system's Qt 6 and KDE Frameworks, with our libghostty-vt (pkgs/libghostty-vt):
# nixpkgs' is too old. Also its KPart (an embeddable terminal for other KDE apps). Remove both once nixpkgs ships Kwi.
#
# Updated nightly by bin/update-pkgs (both). A new Kwi may need a newer libghostty-vt than released (its
# CMakeLists.txt's find_package(Ghostty ...)): its build then fails in CI until libghostty-vt catches up.
{
  lib,
  stdenv,
  callPackage,
  fetchurl,
  cmake,
  pkg-config,
  qt6,
  kdePackages,
}:

let
  # Ours, not nixpkgs' (callPackage would fill a libghostty-vt argument with nixpkgs' snapshot)
  libghostty-vt = callPackage ../libghostty-vt { };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "kwi";
  version = "0.1.0";

  src = fetchurl {
    url = "mirror://kde/stable/kwi/${finalAttrs.version}/kwi-${finalAttrs.version}.tar.xz";
    hash = "sha256-ZCluPv87UbHA/c0NJbJEGyBTcqFzMPOt56fmE7SYBqc=";
  };

  nativeBuildInputs = [
    cmake
    pkg-config
    kdePackages.extra-cmake-modules
    qt6.qtshadertools # Its shaders, compiled at build time (qsb)
    qt6.wrapQtAppsHook
  ];

  # Its CMakeLists.txt's Qt and KDE Frameworks components, then the QML modules it checks for (ecm_find_qmlmodule),
  # which the wrapper adds to the QML import path
  buildInputs = [
    libghostty-vt
    qt6.qtbase
    qt6.qtdeclarative
    qt6.qtshadertools
    qt6.qtsvg
  ]
  ++ (with kdePackages; [
    kcoreaddons
    kconfig
    kguiaddons
    ki18n
    kirigami
    kpty
    kio
    knotifications
    kwindowsystem
    kcolorscheme
    kirigami-addons
    kdbusaddons
    kirigami-app-components
    kparts
    kxmlgui
    kwidgetsaddons
    kiconthemes
    qqc2-desktop-style
    kitemmodels
  ]);

  cmakeFlags = [ (lib.cmakeBool "BUILD_TESTING" false) ];

  meta = {
    description = "GPU-accelerated terminal emulator by KDE, on Ghostty's terminal library";
    homepage = "https://invent.kde.org/utilities/kwi";
    license = with lib.licenses; [
      gpl2Only
      gpl3Only
      bsd2
    ];
    mainProgram = "kwi";
    platforms = lib.platforms.linux;
  };
})
