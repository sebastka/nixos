{
  config,
  lib,
  impermanence,
  ...
}:

# / is a tmpfs (./disko.nix): each boot starts from the configuration alone. What must survive is in /persist (the
# disk's @persist subvolume), bind-mounted back into place; /nix, /home and /boot are subvolumes or partitions of their
# own. A path added below starts empty: copy its current state into /persist before the reboot that mounts it.
{
  imports = [ impermanence.nixosModules.impermanence ];

  fileSystems."/persist".neededForBoot = true; # Before activation: the age key, and the paths below

  environment.persistence."/persist" = {
    hideMounts = true;
    directories = [
      "/var/log" # The journal, nginx's logs
      "/var/lib/nixos" # UIDs and GIDs allocated to users and groups
      "/var/lib/systemd" # Timers' last runs, the random seed, the clock (timesyncd)
      "/var/lib/logrotate" # Its state: when each log was last rotated (modules/nixos/common)
      {
        # DynamicUser services' state: Kea's leases (./dhcp.nix), Stork's agent's certificates (./stork.nix), Vector's
        # position in the journal (./monitoring.nix), cloudflare-dyndns' last address (./acme.nix)
        directory = "/var/lib/private";
        mode = "0700";
      }
      {
        directory = "/var/lib/acme"; # The certificates and the ACME account: no new orders (rate limits) at boot
        user = "acme";
        group = "acme";
      }
      {
        directory = "/var/lib/tailscale"; # Its node key: helios stays the same node, its routes approved
        mode = "0700";
      }
      {
        directory = "/var/lib/unbound"; # The ad blocking list (oisd), and the root's trust anchor
        user = "unbound";
        group = "unbound";
      }
    ];
    files = [
      "/etc/machine-id" # The journal's directory name, and the WAN's DHCP identity (DUID): the same public IP
    ];
  };

  # The host's age key: read by sops-nix during activation, before the bind mounts above, so from /persist directly.
  # Written there by bin/install-host (the host's sops.age.keyFile).
  sops.age.keyFile = lib.mkForce "/persist/var/lib/sops-nix/key.txt";
}
