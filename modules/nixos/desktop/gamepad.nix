{ lib, pkgs, ... }:

# Xbox controllers (One S and later, Series X|S)
{
  # Over Bluetooth (./bluetooth.nix): xpadneo instead of the kernel's generic HID driver, for rumble, the same mapping in
  # every game, and the battery level in the desktop environment. An out-of-tree module, built for each kernel.
  hardware.xpadneo.enable = true;

  # With Microsoft's USB wireless dongle (USB-A): xone, the kernel has no driver for it. Its firmware is unfree. x86 only
  # (boreas has USB-C only, and pairs over Bluetooth). Blacklists xpad (wired controllers: replaced by xpad-noone) and
  # mt76x2u (a MediaTek USB Wi-Fi driver, unused here).
  hardware.xone.enable = pkgs.stdenv.hostPlatform.isx86_64;

  # xone 0.6.1 while nixpkgs' is older than 0.6.0: 0.5.8 doesn't build on Linux 7.4 (snd_card_free_on_error(), removed
  # from the kernel; dlundqvist/xone#236). Applies only then: remove once nixpkgs ships 0.6.0 or later.
  nixpkgs.overlays = [
    (_: prev: {
      linuxPackages_latest = prev.linuxPackages_latest.extend (
        _: kernelPrev: {
          xone =
            if lib.versionOlder kernelPrev.xone.version "0.6.0" then
              kernelPrev.xone.overrideAttrs {
                version = "0.6.1";
                src = prev.fetchFromGitHub {
                  owner = "dlundqvist";
                  repo = "xone";
                  tag = "v0.6.1";
                  hash = "sha256-fSxR+lW9yH1CElmBn95wKSxJcXIxQgpsTzxrglc09rU=";
                };
              }
            else
              kernelPrev.xone;
        }
      );
    })
  ];
}
