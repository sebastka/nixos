{ disko, ... }:

# The system disk (the VM's root DataVolume, homelab repo: k8s/infrastructure/storage/file), built as an image by
# disko (./default.nix). / is a tmpfs, emptied at each boot (./impermanence.nix): the disk holds only the ESP, the store
# and /persist.
{
  imports = [ disko.nixosModules.disko ];

  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/vda"; # The VM's only virtio disk
    imageName = "file";
    # The image's size: grown to the DataVolume's at boot (./impermanence.nix). Room for the closure while building.
    imageSize = "8G";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "512M";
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
        system = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [
              "-f"
              "--label"
              "file-system"
            ];
            subvolumes = {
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
            };
          };
        };
      };
    };
  };

  disko.devices.nodev."/" = {
    fsType = "tmpfs";
    mountOptions = [
      "size=1G"
      "mode=755"
    ];
  };

  # The image is built with qcow2: what CDI's upload takes (./default.nix)
  disko.imageBuilder.imageFormat = "qcow2";
}
