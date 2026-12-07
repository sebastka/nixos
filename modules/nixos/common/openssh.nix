{ config, lib, ... }:

let
  # Every host's SSH host key (hybrid ML-DSA-44/Ed25519), trusted by every host under its short name and FQDN: the
  # public half in hosts/<host>/ssh/ssh_host_mldsa44_ed25519_key.pub, the private half in secrets/<host>.sops.yaml
  hostsDir = ../../../hosts;
  publicKeyFile = host: hostsDir + "/${host}/ssh/ssh_host_mldsa44_ed25519_key.pub";
  publicHostKeys = lib.genAttrs (lib.filter (host: builtins.pathExists (publicKeyFile host)) (
    lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir hostsDir))
  )) (host: lib.trim (builtins.readFile (publicKeyFile host)));

  # A host's other names, trusted too: in tailnets it joined
  extraHostNames = {
    zeus = [ "zeus.sable-hamal.ts.net" ]; # The work tailnet
  };

  mldsa44Key = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
  hostSecrets = ../../../secrets + "/${config.networking.hostName}.sops.yaml";
in
{
  # A missing public key file would silently drop the host from the others' known hosts
  assertions = [
    {
      assertion = publicHostKeys ? ${config.networking.hostName};
      message = "hosts/${config.networking.hostName}/ssh/ssh_host_mldsa44_ed25519_key.pub is missing (or not added to Git: flakes only see tracked files)";
    }
  ];

  programs.ssh.knownHosts = lib.mapAttrs (host: publicKey: {
    hostNames = [
      host
      "${host}.home.karlsen.fr"
    ]
    ++ extraHostNames.${host} or [ ];
    inherit publicKey;
  }) publicHostKeys;

  services.openssh = {
    enable = true;
    authorizedKeysFiles = lib.mkForce [ "/etc/ssh/authorized_keys.d/%u" ];
    # The hybrid key only, from sops-nix (below). Without its secret, sshd generates one at start.
    hostKeys = [
      {
        path = mldsa44Key;
        type = "mldsa44-ed25519";
      }
    ];
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      X11Forwarding = false;
      LoginGraceTime = 10; # Leaves time for the Yubikey touch (sk keys)
      MaxAuthTries = 3;
      AllowTcpForwarding = lib.mkDefault "no"; # No port forwarding by default (ssh -L, -R, -D); a host can allow it (e.g. hosts/zeus)
      # Post-quantum (hybrid) key exchanges only:
      KexAlgorithms = [
        "mlkem768x25519-sha256"
        "sntrup761x25519-sha512"
        "sntrup761x25519-sha512@openssh.com"
      ];
    };
    extraConfig = ''
      AllowAgentForwarding no
      ChannelTimeout *=2h
      UnusedConnectionTimeout 1m
      PrintMotd no

      # SSH CA: uncomment once CA infrastructure is in place
      # TrustedUserCAKeys /etc/ssh/user_ca_key.pub
      # RevokedKeys /etc/ssh/revoked_keys
      # HostCertificate /etc/ssh/ssh_host_mldsa44_ed25519_key-cert.pub
    '';
  };

  # Installed by activation, before sshd starts at boot. A replaced key needs `systemctl restart sshd`.
  sops.secrets.ssh_host_mldsa44_ed25519_key = lib.mkIf (builtins.pathExists hostSecrets) {
    sopsFile = hostSecrets;
    path = mldsa44Key;
  };
}
