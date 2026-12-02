{
  lanzaboote,
  lib,
  pkgs,
  ...
}:

{
  imports = [ lanzaboote.nixosModules.lanzaboote ];

  # Lanzaboote replaces systemd-boot and signs the kernel/initrd with our own Secure Boot keys.
  boot.loader.systemd-boot.enable = lib.mkForce false;

  boot.lanzaboote = {
    enable = true;
    # Pre-generated keys (secrets/<host>-secure-boot.sops.yaml), restored by bin/install-host.
    pkiBundle = "/var/lib/sbctl";

    # On first boot, stage the keys on the ESP and reboot: systemd-boot then enrolls them,
    # provided the firmware is in Setup Mode. Also whenever the ESP has none (a recreated ESP): it then reboots in the
    # middle of the switch, harmlessly (nothing is enrolled outside Setup Mode), and not again once they're there. Microsoft keys are included by default, which GPU option ROMs
    # (geras: NVIDIA, zeus: AMD) and Windows (zeus) need.
    autoEnrollKeys = {
      enable = true;
      autoReboot = true;
    };
  };

  environment.systemPackages = [ pkgs.sbctl ];
}
