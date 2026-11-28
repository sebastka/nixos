{ lib, ... }:

{
  # Pre-generated host keys (see secrets/*-ssh-host-key.sops.yaml), trusted on every host.
  programs.ssh.knownHosts.geras = {
    hostNames = [
      "geras"
      "geras.home.karlsen.fr"
    ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN5F4tGsBn04q+EMOlVyawiG+bn5+hL83bv6aOXfdsxf";
  };
  programs.ssh.knownHosts.zeus = {
    hostNames = [
      "zeus"
      "zeus.home.karlsen.fr"
    ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG9psu/NezOCO5wKx9C/BFkedhU0NC0u2NvguQPMc1ot";
  };
  programs.ssh.knownHosts.hermes = {
    hostNames = [
      "hermes"
      "hermes.home.karlsen.fr"
    ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOC9u+1htkH9v4sUdAddhzGj/b8GtQSiht+cLnAW8+mP";
  };
  programs.ssh.knownHosts.helios = {
    hostNames = [
      "helios"
      "helios.home.karlsen.fr"
    ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIUIgquR5rOTZdnTKZXoU+ekiKRpoigpC61w5oXTeuT8";
  };
  programs.ssh.knownHosts.boreas = {
    hostNames = [
      "boreas"
      "boreas.home.karlsen.fr"
    ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJvkfWlIPiHCpZ4hOcWiI0ZAu+IE+rQFcpJBzpRrcQ4F";
  };
  programs.ssh.knownHosts.file = {
    hostNames = [
      "file"
      "file.home.karlsen.fr"
    ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILEYbm8ze84+MTHPkM86KqYJEp3UGF0wCUcLYOnk2vE/";
  };

  services.openssh = {
    enable = true;
    authorizedKeysFiles = lib.mkForce [ "/etc/ssh/authorized_keys.d/%u" ];
    hostKeys = [
      {
        path = "/etc/ssh/ssh_host_ed25519_key";
        type = "ed25519";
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
    };
    extraConfig = ''
      AllowAgentForwarding no
      ChannelTimeout *=2h
      UnusedConnectionTimeout 1m
      PrintMotd no

      # SSH CA: uncomment once CA infrastructure is in place
      # TrustedUserCAKeys /etc/ssh/user_ca_key.pub
      # RevokedKeys /etc/ssh/revoked_keys
      # HostCertificate /etc/ssh/ssh_host_ed25519_key-cert.pub
    '';
  };
}
