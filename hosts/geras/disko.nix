{ disko, ... }:

{
  imports = [ disko.nixosModules.disko ];

  # Declarative partitioning, used by bin/install-host to wipe, format and mount the disk.
  # Layout: ESP + single LUKS container holding BTRFS subvolumes (swapfile included, so one passphrase); / a tmpfs
  # (./impermanence.nix).
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/nvme0n1"; # Check with lsblk on the live ISO before installing
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [
              "fmask=0077"
              "dmask=0077"
            ];
          };
        };
        luks = {
          size = "100%";
          content = {
            type = "luks";
            name = "cryptroot"; # Passphrase is prompted when formatting, kept as recovery
            settings = {
              allowDiscards = true;
              # Unlock with the Yubikey (FIDO2 + PIN + touch), enrolled by bin/install-host.
              # Falls back to the passphrase prompt if the Yubikey is not plugged in within 10s.
              crypttabExtraOpts = [
                "fido2-device=auto"
                "token-timeout=10"
              ];
            };
            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];
              subvolumes = {
                "@home" = {
                  mountpoint = "/home";
                  mountOptions = [
                    "compress=zstd"
                    # relatime, not noatime: reading a file counts as using it, for ~/.cache's cleanup (modules/home/xdg)
                    "relatime"
                  ];
                };
                "@nix" = {
                  mountpoint = "/nix";
                  mountOptions = [
                    "compress=zstd"
                    "noatime"
                  ];
                };
                "@persist" = {
                  mountpoint = "/persist";
                  mountOptions = [
                    "compress=zstd"
                    "noatime"
                  ];
                };
                "@swap" = {
                  mountpoint = "/.swapvol";
                  swap.swapfile.size = "16G";
                };
              };
            };
          };
        };
      };
    };
  };

  # Emptied at every boot (./impermanence.nix). Only what is written there takes RAM.
  disko.devices.nodev."/" = {
    fsType = "tmpfs";
    mountOptions = [
      "size=4G"
      "mode=755"
    ];
  };
}
