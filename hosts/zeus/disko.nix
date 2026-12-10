{ disko, ... }:

{
  imports = [ disko.nixosModules.disko ];

  # Declarative partitioning, used by bin/install-host to wipe, format and mount the disk.
  # Layout: ESP + single LUKS container holding BTRFS subvolumes (swapfile included, so one unlock); / a tmpfs
  # (./impermanence.nix).
  # Only this disk: the Windows disks (980 PRO 500 GB and 2 TB) and their ESP are left alone (dual boot).
  disko.devices.disk.main = {
    type = "disk";
    # Samsung 970 EVO Plus 500 GB, by serial number: the nvme0n1/1n1/2n1 names can change between boots
    device = "/dev/disk/by-id/nvme-Samsung_SSD_970_EVO_Plus_500GB_S4EVNS0N905239P";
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
            name = "cryptroot"; # Passphrase is prompted when formatting
            settings = {
              allowDiscards = true;
              # Unlocked by the TPM (enrolled after the first boot, ./default.nix): no input, so wake-on-LAN boots
              # all the way. The passphrase otherwise, when the TPM refuses (Secure Boot off or other keys) or
              # nothing is enrolled in it yet. No Yubikey (bin/install-host skips it: tpm2-device below).
              crypttabExtraOpts = [ "tpm2-device=auto" ];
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
      "size=8G"
      "mode=755"
    ];
  };
}
