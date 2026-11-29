{
  config,
  lib,
  pkgs,
  ...
}:

{
  # Smartcard daemon for the Yubikeys' OpenPGP applet (scdaemon uses it, see disable-ccid).
  services.pcscd.enable = true;
  # Without -x (exit after 60 s idle, set by the module): scdaemon doesn't keep pcscd busy, and each exit resets
  # the Yubikeys, which then need their PIN again.
  systemd.services.pcscd.serviceConfig.ExecStart =
    let
      # As set by the module
      package = if config.security.polkit.enable then pkgs.pcscliteWithPolkit else pkgs.pcsclite;
      readerConf = config.environment.etc."reader.conf".source;
      extraArgs = lib.escapeShellArgs config.services.pcscd.extraArgs;
    in
    lib.mkForce [
      ""
      "${lib.getExe package} -f -c ${readerConf} ${extraArgs}"
    ];

  environment.systemPackages = [ pkgs.yubikey-manager ]; # ykman

  # GnuPG agent, also the SSH agent: SSH keys are the OpenPGP authentication subkeys on the Yubikeys, so signing,
  # decryption and SSH all go through scdaemon (PIN once). From home-manager: its sockets follow the GnuPG home
  # (~/.local/share/gnupg, modules/home/programs/gpg), the NixOS ones only the default ~/.gnupg. Its pinentry comes
  # with the desktop environment (modules/nixos/plasma, modules/nixos/gnome, modules/nixos/cinnamon).
  home-manager.sharedModules = [
    (
      { config, lib, ... }:
      {
        services.gpg-agent = {
          enable = true;
          enableSshSupport = true;
          defaultCacheTtl = 36000;
          maxCacheTtl = 36000;
        };
        # GnuPG 2.5 with FreePG's patches (pkgs/gnupg-freepg), for the user's gpg and gpg-agent only (the system's
        # stays nixpkgs' 2.4): 2.4's agent sends the data to sign to scdaemon in one line, so it refuses more than
        # ~476 bytes ("General error", "agent refused operation" in ssh). SSH signs the server's host key too
        # (publickey-hostbound): an SSH certificate (*.home.karlsen.fr) is too large. 2.5 sends it in chunks.
        # Back to pkgs.gnupg once nixpkgs ships 2.5 (with FreePG's patches).
        programs.gpg.package = pkgs.callPackage ../../../pkgs/gnupg-freepg { };
        # GnuPG 2.5 renamed the agent's --supervised (systemd socket activation) to --deprecated-supervised, before
        # removing it: home-manager still passes --supervised, which 2.5 refuses ("invalid option"), so the agent never
        # started and its sockets failed (2026-11-29). Back to home-manager's command with pkgs.gnupg (above).
        systemd.user.services.gpg-agent.Service.ExecStart =
          lib.mkForce "${config.programs.gpg.package}/bin/gpg-agent --deprecated-supervised";

        # For the whole session (graphical apps too), not only interactive shells (enableSshSupport)
        home.sessionVariablesExtra = ''
          export SSH_AUTH_SOCK="$(${config.programs.gpg.package}/bin/gpgconf --list-dirs agent-ssh-socket)"
        '';
      }
    )
  ];
}
