{
  config,
  lib,
  pkgs,
  impermanence,
  ...
}:

# / is a tmpfs (./disko.nix): each boot starts from the configuration alone. What must survive is in /persist (the
# disk's @persist subvolume), bind-mounted back into place.
{
  imports = [ impermanence.nixosModules.impermanence ];

  fileSystems."/persist".neededForBoot = true; # Before activation: the age key, and the paths below

  environment.persistence."/persist" = {
    hideMounts = true;
    directories = [
      "/var/log" # The journal, Kopia's logs
      "/var/lib/nixos" # UIDs and GIDs allocated to users and groups
      "/var/lib/systemd" # Timers' last runs, the random seed
      "/var/lib/logrotate" # Its state: when each log was last rotated (modules/nixos/common)
      "/var/lib/nfs" # NFS state: clients' locks and NFSv4 recovery, so clients reclaim after a reboot
      {
        directory = "/var/lib/kopia"; # Repository connection (./backup.nix)
        mode = "0700";
      }
      "/var/cache/kopia" # Kopia's cache: rebuilt from S3 otherwise
      "/var/lib/kopia-status" # Last results, read by Zabbix
      "/home"
    ];
    files = [
      "/etc/machine-id" # The journal's directory name, among others
    ];
  };

  # Users' homes, in /persist/home: activation creates them before /home is mounted (in the tmpfs, then hidden), so
  # again once mounted, when missing (the first boot)
  systemd.tmpfiles.rules = lib.mapAttrsToList (
    name: user: "d ${user.home} ${user.homeMode} ${name} ${user.group} -"
  ) (lib.filterAttrs (_: user: user.isNormalUser && user.createHome) config.users.users);

  # The host's age key: read by sops-nix during activation, before the bind mounts above, so from /persist directly.
  # Placed there in the image (./default.nix).
  sops.age.keyFile = lib.mkForce "/persist/var/lib/sops-nix/key.txt";

  # The disk grows with its DataVolume: its last partition, then its file system, at each boot (no-ops once grown). Not
  # boot.growPartition, which grows the partition holding /, a tmpfs here.
  systemd.services.grow-system-disk = {
    description = "Grow the system disk's partition and file system";
    wantedBy = [ "multi-user.target" ];
    after = [ "persist.mount" ];
    path = [
      pkgs.cloud-utils
      pkgs.btrfs-progs
      pkgs.util-linux
      pkgs.gawk
      pkgs.gnused
    ];
    serviceConfig.Type = "oneshot";
    script = ''
      growpart /dev/vda 2 || [ $? -eq 1 ] # 1: nothing to grow
      btrfs filesystem resize max /persist
    '';
  };
}
