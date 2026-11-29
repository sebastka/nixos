{ modulesPath, pkgs, ... }:

# file: KubeVirt VM in the homelab cluster (k8s/infrastructure/storage/file there), the NFS server
# (file.home.karlsen.fr). Its system disk: ./disko.nix, with / emptied at each boot (./impermanence.nix).
#
# Installing it (on zeus, in a private directory: the image and the state hold secrets):
# 1. From the running file, its state (root's, all of it): the journal's and Kopia's continuity, the UIDs and GIDs
#    of its users, NFS clients' state (their reclaims after the move), Kopia's repository connection. NFS stopped first:
#      ssh -t file.home.karlsen.fr 'sudo systemctl stop nfs-server && sudo tar -C / -cf ~/state.tar etc/machine-id \
#        var/lib/nixos var/lib/nfs/nfsdcld var/lib/nfs/sm var/lib/nfs/v4recovery var/lib/kopia var/log && sudo chown $USER ~/state.tar'
#      ssh file.home.karlsen.fr 'cat ~/state.tar && shred -u ~/state.tar' | ssh zeus.home.karlsen.fr 'umask 077; cat > /tmp/file-image/state.tar'
#    and sebastian's home, his: ssh file.home.karlsen.fr 'tar -C ~ -cf - .' > home.tar (on zeus, likewise)
# 2. Stop the old VM (homelab), then build the image, with the host's age key and that state in /persist (so sops-nix
#    installs its secrets, the SSH host key among them, from the first boot):
#      nix build .#nixosConfigurations.file.config.system.build.diskoImagesScript
#      mkdir state && tar -C state -xf state.tar
#      sops decrypt --extract '["age_key"]' <repo>/secrets/file-age-key.sops.yaml > age.key
#      <repo>/result --post-format-files age.key /persist/var/lib/sops-nix/key.txt \
#        $(for p in etc/machine-id var/lib/nixos var/lib/nfs var/lib/kopia var/log; do echo --post-format-files state/$p /persist/$p; done)
#      shred -u age.key state.tar && rm -rf state    # Kopia's repository password is in state/var/lib/kopia
# 3. Upload file.qcow2 into the VM's root DataVolume (it waits for an upload, see the homelab's manifests); the VM
#    starts by itself once it is in. Then delete the image:
#      kubectl port-forward -n cdi svc/cdi-uploadproxy 18443:443 &
#      virtctl image-upload dv file-root -n file --no-create --image-path=file.qcow2 \
#        --uploadproxy-url=https://127.0.0.1:18443 --insecure
#      shred -u file.qcow2
# 4. Check: `ssh file.home.karlsen.fr` passes the pinned host key check (./ssh/ssh_host_mldsa44_ed25519_key.pub). Then
#    sebastian's home: ssh file.home.karlsen.fr 'tar -C ~ -xf -' < home.tar && shred -u home.tar
# 5. Format the data disk once, if it is new (sudo):
#      mkfs.btrfs -L samsung_storage /dev/nvme0n1    # then the shares' directories under /mnt/data_disk1 (./nfs.nix)
{
  imports = [
    "${modulesPath}/profiles/qemu-guest.nix" # Virtio drivers in the initrd
    ./disko.nix
    ./impermanence.nix
    ./nfs.nix
    ./backup.nix
    ./firewall.nix
    ../../modules/nixos/common
    ../../modules/nixos/server
  ];

  networking.hostName = "file";
  nixpkgs.hostPlatform = "x86_64-linux"; # No hardware-configuration.nix: the virtual hardware is KubeVirt's

  # KubeVirt's VM: its serial console (virtctl console file), its guest agent (KubeVirt's guest-exec, status)
  boot.kernelParams = [ "console=ttyS0" ];
  systemd.services."serial-getty@ttyS0".enable = true;
  services.qemuGuest.enable = true;
  boot.loader.timeout = 0;
  # UEFI without persistent variables (KubeVirt's default): systemd-boot from the ESP's fallback path, no boot entry
  boot.loader.efi.canTouchEfiVariables = false;

  # Virtual disks have no SMART. smartctl stays (modules/nixos/server).
  services.smartd.enable = false;

  # PDF tools for the shares' documents (pdfunite, pdfseparate, pdftotext...)
  environment.systemPackages = [ pkgs.poppler-utils ];

  # Zabbix's passive checks: inside the cluster, from the server's pod address (unmasqueraded), not its node's
  services.zabbixAgent.passiveSources = [ (import ../helios/lan.nix).clusterPods ];
  # Its interface in Zabbix: a stable name, the Service in front of the VM's pod, whose address changes at each restart. Sent at each autoregistration (each agent start), which updates the host's default interface: without it, the connection's address, the pod's new one.
  services.zabbixAgent.settings.HostInterface = "zabbix-agent.file.svc.cluster.local";

  # Its system disk is slow at small synced writes (a replicated Longhorn volume: ~5 ms per sync, 2026-11-29), and
  # installing store paths is mostly that. With 16 substitutions at once, Nix stopped reading its downloads while
  # writing, until curl gave up ("Timeout was reached", 5 retries each): fewer at once, each one flowing, and more time
  # before a download counts as stalled
  nix.settings = {
    max-substitution-jobs = 4; # 16 by default
    stalled-download-timeout = 900; # Seconds, 300 by default
  };

  # Bridge binding: the VM gets its pod's address by DHCP from virt-launcher, so it sees the NFS clients'
  # real addresses, which the exports rely on (masquerade would show them all as 10.0.2.1).
  # Matched by type, not MAC: the VM gets its pod's MAC (new on every start), the one Cilium sends the pod's traffic
  # to. A MAC pinned in the VirtualMachine would differ from it, and the VM would never see its inbound traffic.
  systemd.network.networks."10-pod" = {
    matchConfig.Type = "ether";
    networkConfig.DHCP = "ipv4";
  };

  system.stateVersion = "26.05";
}
