# libghostty-vt (Ghostty's terminal emulation library), the 1.0.1 release: nixpkgs' libghostty-vt is a pre-1.0 snapshot
# (0.1.0-unstable), too old for Kwi (pkgs/kwi), which needs 1.0.1 or later. Built as Kwi's Flatpak does: Zig 0.17, the
# release's tarball (it builds the library only, its version from its LIB_VERSION file), and its Zig dependencies from
# upstream's -deps tarball (one directory per package hash: Zig's --system layout), instead of nixpkgs' generated
# deps.nix. Remove with pkgs/kwi once nixpkgs ships Kwi.
#
# The version follows Kwi's needs (its CMakeLists.txt's find_package(Ghostty ...)), not upstream's releases, so not
# bin/update-pkgs. To update: version and both hashes.
{
  lib,
  stdenv,
  fetchurl,
  fetchzip,
  pkg-config,
  zig_0_17,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "libghostty-vt";
  version = "1.0.1";

  src = fetchurl {
    url = "https://release.files.ghostty.org/libghostty-vt/${finalAttrs.version}/libghostty-vt-${finalAttrs.version}.tar.gz";
    hash = "sha256-Mz386XZB75tTa7ngiQethquqraUOj3QXtw2ShK3vN6o=";
  };

  deps = fetchzip {
    url = "https://release.files.ghostty.org/libghostty-vt/${finalAttrs.version}/libghostty-vt-${finalAttrs.version}-deps.tar.gz";
    hash = "sha256-bqi6TjqxfMtLYyStfHeqZBPsapfdJHVT3ILxL7u+kEQ=";
  };

  __structuredAttrs = true;
  strictDeps = true;

  nativeBuildInputs = [
    pkg-config
    zig_0_17
  ];

  dontSetZigDefaultFlags = true;
  zigBuildFlags = [
    "--system"
    "${finalAttrs.deps}"
    "-Doptimize=ReleaseFast"
    "-Dcpu=baseline" # Any CPU of the architecture, not the builder's
  ];

  outputs = [
    "out"
    "dev"
  ];

  # The static library with the headers (dev), as nixpkgs': out keeps the shared one only
  postInstall = ''
    mkdir -p "$dev/lib"
    mv "$out/lib/libghostty-vt.a" "$dev/lib/"
  '';

  # Both files point to dev, where they were moved: the static .pc's prefix to dev (its library), and the CMake
  # config's shared library directory to out (the config's own provision for packagers like nixpkgs)
  postFixup = ''
    substituteInPlace "$dev/lib/pkgconfig/libghostty-vt-static.pc" --replace-fail "prefix=$out" "prefix=$dev"
    substituteInPlace "$dev/lib/cmake/ghostty-vt/ghostty-vt-config.cmake" \
      --replace-fail 'set(_ghostty_vt_shared_libdir "''${_ghostty_vt_libdir}")' \
        "set(_ghostty_vt_shared_libdir \"$out/lib\")"
  '';

  meta = {
    description = "Ghostty's terminal emulation library (VT sequence parsing and terminal state)";
    homepage = "https://ghostty.org/";
    license = lib.licenses.mit;
    pkgConfigModules = [ "libghostty-vt" ];
    platforms = lib.platforms.linux;
  };
})
