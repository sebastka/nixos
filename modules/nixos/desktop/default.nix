{
  lib,
  pkgs,
  ...
}:

let
  # Chromium's key (its saved passwords and cookies) in the Secret Service on every desktop environment, through
  # libsecret: by default, its KWallet API on Plasma. The same item whatever the keyring (KWallet, GNOME Keyring), so it
  # follows with bin/keyring-export and bin/keyring-import. Only its wrapper changes: the browser stays cached.
  chromium = pkgs.chromium.override { commandLineArgs = "--password-store=gnome-libsecret"; };
in

{
  imports = [
    ./audio.nix
    ./battery.nix
    ./bluetooth.nix
    ./docker.nix
    ./podman.nix
    ./sandboxed-apps.nix
    ./fonts.nix
    ./gamepad.nix
    ./gnupg.nix
    ./laptop.nix
    ./networkmanager.nix
    ./syncthing.nix
    ./tailscale.nix
    ./tern.nix
  ];

  # User configuration for every user on desktops (home-manager)
  home-manager.sharedModules = [
    { programs.webApps.package = chromium; }
    # Default apps: ~/.config/mimeapps.list from home-manager, each set next to its app (here, the desktop
    # environment's modules, modules/home/programs...). Read-only: "Always open with" and apps' "set as default" no
    # longer save. force: replaces the file apps wrote before.
    {
      xdg.mimeApps = {
        enable = true;
        defaultApplications =
          lib.genAttrs [
            "x-scheme-handler/http"
            "x-scheme-handler/https"
            "text/html"
            "application/xhtml+xml"
          ] (_: "firefox.desktop")
          // lib.genAttrs [
            "x-scheme-handler/mailto"
            "x-scheme-handler/mid"
            "message/rfc822"
            "text/calendar" # Invitations (.ics)
            "x-scheme-handler/net.thunderbird" # Its own links (OAuth logins...)
          ] (_: "thunderbird.desktop")
          // lib.genAttrs [
            "x-scheme-handler/tg"
            "x-scheme-handler/tonsite"
          ] (_: "org.telegram.desktop.desktop")
          # Documents: ArtCraft's apps, sandboxed (sandboxed-apps.nix). Euro-Office for the rest (old Excel and
          # PowerPoint files, presentations...)
          // {
            "application/pdf" = "ai.storyteller.pdfcraft.desktop";
          }
          # Word processing only: not the HTML, Markdown and TeX its desktop file also declares
          // lib.genAttrs [
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
            "application/vnd.openxmlformats-officedocument.wordprocessingml.template"
            "application/vnd.ms-word.document.macroEnabled.12"
            "application/vnd.ms-word.template.macroEnabled.12"
            "application/msword"
            "application/msword-template"
            "application/vnd.oasis.opendocument.text"
            "application/rtf"
            "text/rtf"
          ] (_: "ai.storyteller.wordcraft.desktop")
          // lib.genAttrs [
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            "application/vnd.ms-excel.sheet.macroEnabled.12"
            "application/vnd.ms-excel.sheet.binary.macroEnabled.12"
            "application/vnd.oasis.opendocument.spreadsheet"
            "text/csv"
            "text/tab-separated-values"
          ] (_: "ai.storyteller.gridcraft.desktop");
      };
      xdg.configFile."mimeapps.list".force = true;
    }
    ../../home/programs/coding-agents
    ../../home/programs/node
    ../../home/programs/ops
    ../../home/programs/vscode
    # ../../home/programs/zed
  ];

  # Norwegian keyboard by default, as the console (modules/nixos/common)
  services.xserver.xkb.layout = lib.mkDefault "no";

  # /etc/hosts as a file, not a link to the store: temporary entries with `sudo -e /etc/hosts`, effective at once,
  # until the next switch or boot rewrites it from networking.hosts (lasting entries go there).
  environment.etc.hosts.mode = "0644";
  networking.extraHosts = ''
    # 100.120.159.240  controller.do.fjordmail.no
    # 100.119.119.227  sandbox.do.fjordmail.no
    # 100.104.98.178   web.do.fjordmail.no
    # 129.212.170.25   whoami-public.controller.do.fjordmail.no
    # XXX              whoami-public.sandbox.do.fjordmail.no
    # 68.183.243.94    whoami-public.web.do.fjordmail.no
  '';

  services.printing.enable = true;

  # TeamViewer (remote support, unfree): the app, and its daemon (teamviewerd, as root, connected to TeamViewer's
  # servers), which the app needs. The daemon isn't started at boot: `sudo systemctl start teamviewerd` before opening
  # the app, `sudo systemctl stop teamviewerd` after. Its ID and settings in /var/lib/teamviewer, persisted
  # (hosts/<host>/impermanence.nix)
  services.teamviewer.enable = true;
  systemd.services.teamviewerd.wantedBy = lib.mkForce [ ];

  # NFS client (mount.nfs, the kernel's NFS support): file.home.karlsen.fr's shares (hosts/file), mounted by hand or
  # from the file manager. Not a server: nothing is exported from desktops.
  boot.supportedFilesystems.nfs = true;

  # No screen reader (Orca, on with Plasma and GNOME), nor speech synthesis (speech-dispatcher, which Orca requires):
  # unused. Started by Firefox listing voices, speech-dispatcher left a zombie per speech engine it probed without
  # having it.
  services.orca.enable = false;
  services.speechd.enable = false;

  # Not asking at each start to be the default app: mimeapps.list is read-only (home-manager, above), so they couldn't
  # record it, and the defaults are set there instead
  programs.firefox = {
    enable = true;
    preferences."browser.shell.checkDefaultBrowser" = false;
  };
  programs.thunderbird = {
    enable = true;
    preferences."mail.shell.checkDefaultClient" = false;
  };

  environment.systemPackages =
    with pkgs;
    [
      libsecret # secret-tool: secrets in the keyring
      chromium # Also runs the web apps (modules/home/programs/web-apps, above)
      # Ladybird: a new, independent browser engine (not Chromium's, Gecko's or WebKit's), pre-alpha; nixpkgs builds a
      # snapshot of its main branch (it has no releases yet). Stable's: cached, unstable's isn't
      ladybird
      # RAR archives (also extracted by Ark and Dolphin on Plasma through it). Unfree: not in cache.nixos.org, built by
      # our CI (cache.yaml), small
      unrar
      element-desktop # Matrix client (Electron), on matrix-rust-sdk's encryption. Its tray icon: "Show tray icon and minimise window to it on close", in its settings. Several accounts: one profile each (--profile, users/<user>/desktop.nix)
    ]
    ++ [
      php # The CLI (php), with its default extensions
      php.packages.composer # Built on the php above
      (callPackage ../../../pkgs/wu { }) # Code editor (a Zed fork), not in nixpkgs
      (callPackage ../../../pkgs/rscode { }) # Code editor (VS Code rebuilt in Rust), not in nixpkgs
      helix # Modal terminal editor (hx)
    ];
}
