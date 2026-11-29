# GnuPG 2.5 with FreePG's patches (https://freepg.org: Arch, Debian, Fedora and nixpkgs apply them), on nixpkgs'
# gnupg (2.4, upstream end of life 2026-06-30): nixpkgs keeps 2.4 until FreePG's patches apply to 2.5
# (https://github.com/NixOS/nixpkgs/pull/515601). FreePG keeps it standard OpenPGP (--compliance=openpgp by default,
# not GnuPG's LibrePGP), and 2.5's agent signs on smartcards in SETDATA --append chunks: 2.4 refuses more than ~476
# bytes, too little for SSH with a certificate (modules/nixos/desktop/gnupg.nix).
#
# The version follows FreePG's tags (https://gitlab.com/freepg/gnupg/-/tags, source-<version>-freepg), not upstream's,
# so not bin/update-pkgs: upstream's newer releases are left out until FreePG tags them. 2.5.21 lacks 2.5.22-2.5.23's
# security fixes (gpgsm printf with --debug x509, dirmngr and scdaemon out-of-bounds), accepted until FreePG's next tag
# (FreePG's 2.5.21 patches don't apply to 2.5.24). To update: version, both hashes, and check that the patches apply.
# nixpkgs' own patches are replaced too: static.patch (static builds only) and fix-libusb-include-path.patch (in
# postPatch, below).
{
  lib,
  gnupg,
  fetchurl,
  fetchFromGitLab,
  autoreconfHook,
  pcsclite,
}:

let
  version = "2.5.21";

  freepg = fetchFromGitLab {
    owner = "freepg";
    repo = "gnupg";
    tag = "source-${version}-freepg";
    hash = "sha256-P3XdRnnVJuYe80S6wTMmmCO4jWBbUIkHkLKA75qSnNg=";
  };
  # The series' patches (master-freepg/), but its GitLab CI one and the temporarily reverted ones (*.temp-revert).
  # Listed, as nixpkgs does: reading the directory would fetch it during evaluation.
  freepgPatches = map (patch: "${freepg}/master-freepg/${patch}") [
    "0002-gpg-accept-subkeys-with-a-good-revocation-but-no-sel.patch"
    "0003-gpg-allow-import-of-previously-known-keys-even-witho.patch"
    "0004-tests-add-test-cases-for-import-without-uid.patch"
    "0005-gpg-drop-import-clean-from-default-keyserver-import-.patch"
    "0008-avoid-systemd-deprecation-warning.patch"
    "0009-Add-systemd-support-for-keyboxd.patch"
    "0010-Ship-sample-systemd-unit-files.patch"
    "0011-el-gamal-default-to-3072-bits.patch"
    "0012-gpg-default-digest-algorithm-SHA512.patch"
    "0013-gpg-Prefer-SHA-512-and-SHA-384-in-personal-digest.patch"
    "0018-Avoid-simple-memory-dumps-via-ptrace.patch"
    "0019-Disallow-compressed-signatures-and-certificates.patch"
    "0020-ssh-agent-emulation-under-systemd-inject-SSH_AUTH_SO.patch"
    "0022-gpg-emit-RSA-pubkey-algorithm-when-in-compatibility-.patch"
    "0023-gpg-Reintroduce-openpgp-as-distinct-from-rfc4880.patch"
    "0024-gpg-Emit-LibrePGP-material-only-in-compliance-gnupg.patch"
    "0025-gpg-gpgconf-list-report-actual-compliance-mode.patch"
    "0026-gpg-Default-to-compliance-openpgp.patch"
    "0027-gpg-Fix-newlines-in-Cleartext-Signature-Framework-CS.patch"
    "0028-Revert-Remove-the-default-keyserver.patch"
    "0029-Add-keyboxd-systemd-support.patch"
    "0033-Support-large-RSA-keygen-in-non-batch-mode.patch"
    "0034-gpg-Verify-Text-mode-Signatures-over-binary-Literal-.patch"
    "0037-fix-up-version-reporting.patch"
    "0040-Add-missing-test-files-to-EXTRA_DIST.patch"
    "0041-skip-trust-packets-during-import-restore.patch"
    "0042-compat-ignore-truncated-line.patch"
    "0043-fail-on-unprintable-armor-headers.patch"
  ];
in
gnupg.overrideAttrs (old: {
  inherit version;
  src = fetchurl {
    url = "https://www.gnupg.org/ftp/gcrypt/gnupg/gnupg-${version}.tar.bz2";
    hash = "sha256-468sjKpGpmqTKfp8aICvJgRRkU2BlZW+q8LCZZezE1I=";
  };

  # FreePG's 2.5 series instead of nixpkgs' patches (its FreePG 2.4 series, and its own for static builds)
  patches = freepgPatches;

  # FreePG's 0028 restores the default keyserver in configure.ac only: configure regenerated
  nativeBuildInputs = old.nativeBuildInputs ++ [ autoreconfHook ];

  postPatch = ''
    # Regenerated outside upstream's git checkout, configure would make it a beta ("2.5.21-unknown", a development
    # version, as gpg --version says): autogen.sh --find-version reports the release instead
    substituteInPlace autogen.sh \
      --replace-fail $'      beta=yes\n      tmp="-unknown"' $'      beta=no\n      tmp=""'

    # As nixpkgs' fix-libusb-include-path.patch (on configure, regenerated here): libusb's headers through pkg-config,
    # not in /usr. Otherwise scdaemon builds without its own USB driver (CCID), which disable-ccid doesn't use anyway.
    substituteInPlace configure.ac --replace-fail \
      $'for _incdir in "" "/usr/include/libusb-1.0" \\\n       "/usr/local/include/libusb-1.0" "/usr/pkg/include/libusb-1.0"; do' \
      'for _incdir in "$($PKG_CONFIG --variable=includedir libusb-1.0)/libusb-1.0"; do'

    # As nixpkgs: keys.openpgp.org as the default keyserver (it verifies keys), and pcsclite from the store
    substituteInPlace configure.ac --replace-fail "hkps://keyserver.ubuntu.com" "hkps://keys.openpgp.org"
    substituteInPlace doc/dirmngr.texi --replace-fail "https://keyserver.ubuntu.com" "https://keys.openpgp.org"
    sed -i 's,"libpcsclite\.so[^"]*","${lib.getLib pcsclite}/lib/libpcsclite.so",g' scd/scdaemon.c
  '';
})
