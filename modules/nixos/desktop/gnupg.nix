{
  config,
  lib,
  pkgs,
  pkgs-unstable,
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
        # GnuPG 2.5 (nixpkgs' gnupg_25_experimental, unstable's: with FreePG's patches), for the user's gpg and
        # gpg-agent only (the system's stays nixpkgs' 2.4): 2.4's agent sends the data to sign to scdaemon in one line,
        # so it refuses more than ~476 bytes ("General error", "agent refused operation" in ssh). SSH signs the
        # server's host key too (publickey-hostbound): an SSH certificate (*.home.karlsen.fr) is too large. 2.5 sends
        # it in chunks. pkgs.gnupg once nixpkgs' default is 2.5.
        programs.gpg.package = pkgs-unstable.gnupg_25_experimental;

        # The agent as a plain service started at login, which creates its own sockets (at the paths above), not
        # socket-activated by systemd: GnuPG 2.5 deprecated that (--supervised, now --deprecated-supervised, to be
        # removed). home-manager still passes --supervised, which 2.5 refuses: no agent (2026-11-29). Its socket units
        # stay defined but are never started, and the service stops any still running (they'd hold its sockets).
        # --daemon forks even with --no-detach: Type=forking, systemd then follows the agent itself. With the graphical
        # session, not at login: pinentry (for SSH) needs its display (WAYLAND_DISPLAY), which Plasma passes to systemd
        # only then. gpg also starts an agent itself when none answers (e.g. gpg-email-key, modules/home/programs/gpg,
        # earlier at login): stopped first, the service's own takes over (no PIN cached yet).
        systemd.user.services.gpg-agent = {
          Unit = {
            Requires = lib.mkForce [ ];
            RefuseManualStart = lib.mkForce false;
            After = lib.mkForce [ "graphical-session.target" ];
            PartOf = [ "graphical-session.target" ];
            Conflicts = [
              "gpg-agent.socket"
              "gpg-agent-ssh.socket"
            ];
          };
          Service = {
            Type = "forking";
            ExecStartPre = "-${config.programs.gpg.package}/bin/gpgconf --kill gpg-agent";
            ExecStart = lib.mkForce "${config.programs.gpg.package}/bin/gpg-agent --daemon";
            ExecStop = "${config.programs.gpg.package}/bin/gpgconf --kill gpg-agent";
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };
        systemd.user.sockets.gpg-agent.Install.WantedBy = lib.mkForce [ ];
        systemd.user.sockets.gpg-agent-ssh.Install.WantedBy = lib.mkForce [ ];
        # What needs an SSH agent waits for the service, not the socket unit
        sshAuthSock.systemd.socketProviderUnit = lib.mkForce "gpg-agent.service";

        # For the whole session (graphical apps too), not only interactive shells (enableSshSupport)
        home.sessionVariablesExtra = ''
          export SSH_AUTH_SOCK="$(${config.programs.gpg.package}/bin/gpgconf --list-dirs agent-ssh-socket)"
        '';
      }
    )
  ];
}
