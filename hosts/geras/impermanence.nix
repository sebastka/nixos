{
  config,
  lib,
  impermanence,
  ...
}:

# / is a tmpfs (./disko.nix): each boot starts from the configuration alone. What must survive is in /persist (the
# @persist subvolume), bind-mounted back into place; /nix, /home and /boot are subvolumes or partitions of their own
# (Nix builds in /nix/var/nix/builds, not in the tmpfs). A path added below starts empty: copy its current state into
# /persist before the reboot that mounts it.
{
  imports = [ impermanence.nixosModules.impermanence ];

  fileSystems."/persist".neededForBoot = true; # Before activation: the age key, and the paths below

  environment.persistence."/persist" = {
    hideMounts = true;
    directories = [
      "/var/log" # The journal
      "/var/lib/nixos" # UIDs and GIDs allocated to users and groups
      "/var/lib/systemd" # Timers' last runs, the random seed, backlight and rfkill states
      "/var/lib/logrotate" # Its state: when each log was last rotated (modules/nixos/common)
      {
        directory = "/var/lib/private"; # DynamicUser services' state
        mode = "0700";
      }
      {
        directory = "/var/lib/sbctl"; # Secure Boot keys (../../modules/nixos/secure-boot.nix): lanzaboote signs with them
        mode = "0700";
      }
      {
        directory = "/var/lib/tailscale"; # Its profiles (tailnets) and node keys
        mode = "0700";
      }
      {
        directory = "/var/lib/bluetooth"; # Pairings
        mode = "0700";
      }
      {
        directory = "/var/lib/teamviewer"; # Its ID and settings (../../modules/nixos/desktop/default.nix)
        mode = "0700";
      }
      "/var/lib/boltd" # Thunderbolt devices' authorizations (docks...)
      {
        # Connections: Wi-Fi networks joined by hand (the home one comes from sops), Tailscale's profiles (plasma-nm-ts)
        directory = "/etc/NetworkManager/system-connections";
        mode = "0700";
      }
      "/var/lib/NetworkManager" # DHCP leases, known Wi-Fi access points
      "/var/lib/cups" # Printers
      "/var/lib/fwupd" # Firmware updates' history
      "/var/lib/power-profiles-daemon" # The last power profile
      "/var/lib/AccountsService" # Users' icons and sessions, for the login screen
      {
        directory = "/var/lib/colord"; # Color profiles' assignments
        user = "colord";
        group = "colord";
      }
      {
        directory = "/var/lib/sddm"; # The login screen's last user and session
        user = "sddm";
        group = "sddm";
      }
    ];
    files = [
      "/etc/machine-id" # The journal's directory name, among others
    ];
  };

  # The host's age key: read by sops-nix during activation, before the bind mounts above, so from /persist directly.
  # Written there by bin/install-host (the host's sops.age.keyFile).
  sops.age.keyFile = lib.mkForce "/persist/var/lib/sops-nix/key.txt";
}
