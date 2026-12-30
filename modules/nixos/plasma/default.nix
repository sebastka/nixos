{
  self,
  lib,
  pkgs,
  ...
}:

# KDE Plasma 6, with SDDM: a desktop environment, next to modules/nixos/desktop (one per host: this,
# modules/nixos/gnome or modules/nixos/cinnamon). Secrets: KWallet (also for libsecret), unlocked at login by SDDM's
# PAM.
{
  imports = [ self.inputs.plasma-nm-ts.nixosModules.default ];

  # Enable the X11 windowing system (also required for Wayland on most setups).
  services.xserver.enable = true;

  services.displayManager.sddm.enable = true;
  # Auto-unlock KWallet at login using the SDDM login password via PAM, so no separate passphrase is prompted.
  security.pam.services.sddm.kwallet.enable = true;
  services.desktopManager.plasma6.enable = true;
  # No Flatpak: Discover only installs Flatpaks and firmware here (its Flatpak backend creates
  # ~/.local/share/flatpak). Firmware updates stay available with fwupdmgr.
  environment.plasma6.excludePackages = [ pkgs.kdePackages.discover ];
  # Nor Plasma Browser Integration's Flatpak integrator, which writes its host into ~/.var/app/<browser> of known
  # Flatpak browsers at every login. A default for every user (/etc/xdg is in KDE's config path). kded5rc, even for
  # KF6's kded (it reads no kded6rc).
  environment.etc."xdg/kded5rc".text = ''
    [Module-browserintegrationflatpakintegrator]
    autoload=false
  '';

  # No file indexing (Baloo, part of Plasma): indexing off by default for every user (/etc/xdg, as kded5rc above),
  # its service masked, and file search off in KRunner and the launcher (they would query an empty index)
  environment.etc."xdg/baloofilerc".text = ''
    [Basic Settings]
    Indexing-Enabled=false
  '';
  systemd.user.services.kde-baloo.enable = false;
  environment.etc."xdg/krunnerrc".text = ''
    [Plugins]
    baloosearchEnabled=false
  '';

  # No push notification relay (KUnifiedPush, part of Plasma): for apps like NeoChat or Tokodon, none installed
  systemd.user.services.kunifiedpush-distributor.enable = false;

  # Laptops: the low battery warning at 20 % (10 % by default), for every user (/etc/xdg, as kded5rc above). Its
  # critical level and action (5 %: sleep) stay. Charge thresholds: modules/nixos/desktop/battery.nix.
  environment.etc."xdg/powerdevilrc".text = ''
    [BatteryManagement]
    BatteryLowLevel=20
  '';

  # Tailscale profiles as NetworkManager VPN connections, in Plasma's network applet (testing, instead of KTailctl).
  # Tailscale itself: modules/nixos/desktop/tailscale.nix. Prototype: connections are made with nmcli, e.g.
  #   nmcli connection add type vpn vpn-type tailscale con-name "Tailscale (private)" vpn.data profile=karlsen.fr
  services.plasma-nm-ts.enable = true;

  environment.systemPackages = [
    pkgs.kdePackages.kate
    pkgs.haruna # KDE's video player (on mpv: FFmpeg's codecs, VA-API hardware decoding)
    pkgs.kdePackages.ktorrent # KDE's BitTorrent client
    pkgs.kdePackages.kdepim-addons # The Digital Clock's "PIM Events" calendar plugin: Akonadi's calendars (Merkuro's CalDAV ones, from programs.kde-pim, on by default with Plasma) in its calendar. Enabled per user in its settings (Calendar)
    pkgs.kdePackages.akonadi-calendar # Akonadi's calendar serializer (akonadi_serializer_kcalcore), which plasmashell finds in the system profile: without it, the PIM Events plugin gets every event without its content ("Item ... has no payload") and shows none. Merkuro is wrapped with its own; programs.kde-pim installs only the contacts' (akonadi-contacts)
    self.inputs.texel.packages.${pkgs.stdenv.hostPlatform.system}.texel-desktop  # Texel's desktop app (a PlayStation emulator, Kirigami): its CI's build, on its own nixpkgs (flake.nix), imported by the cache workflow (bin/import-closure)
    (pkgs.callPackage ../../../pkgs/kwi { }) # KDE's new terminal (GPU-rendered), next to Konsole: not in nixpkgs yet
  ];

  home-manager.sharedModules = [
    ../../home/programs/dolphin
    # Kwi (above) with Konsole's look: its Breeze color scheme (dark gray #232627, Breeze's colors), one of the Konsole
    # schemes it ships, instead of its default "system" (from the Plasma colors: black). Only this key, at each switch:
    # Kwi writes the rest of ~/.config/kwiterminalrc itself (its settings dialog), so it can't be a read-only file.
    (
      { config, lib, ... }:
      {
        home.activation.kwiColorScheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 \
            --file ${lib.escapeShellArg "${config.xdg.configHome}/kwiterminalrc"} \
            --group Appearance --key ColorScheme konsole:Breeze.colorscheme
        '';
      }
    )
    # gpg-agent's PIN prompt (modules/nixos/desktop/gnupg.nix), Qt
    { services.gpg-agent.pinentry.package = pkgs.pinentry-qt; }

    # The task manager's launchers by application ID, not by path: one pinned from a running window is saved as its
    # desktop file in the Nix store (file:///nix/store/...-system-path/share/applications/x.desktop), which garbage
    # collection deletes with its generation, leaving a blank icon. Rewritten to applications:x.desktop at each login,
    # before the shell reads its config.
    (
      { config, ... }:
      {
        systemd.user.services.plasma-launchers-by-id = {
          Unit = {
            Description = "Plasma's pinned launchers by application ID instead of Nix store paths";
            Before = [ "plasma-plasmashell.service" ];
          };
          Service = {
            Type = "oneshot";
            ExecStart = lib.getExe (
              pkgs.writeShellApplication {
                name = "plasma-launchers-by-id";
                runtimeInputs = [ pkgs.gnused ];
                text = ''
                  file=${lib.escapeShellArg "${config.xdg.configHome}/plasma-org.kde.plasma.desktop-appletsrc"}
                  [ -f "$file" ] || exit 0
                  sed -i -E 's#file:///nix/store/[^,]*/share/applications/([^,/]+\.desktop)#applications:\1#g' "$file"
                '';
              }
            );
          };
          Install.WantedBy = [ "plasma-workspace.target" ];
        };
      }
    )
    # Plasma's apps by default (xdg.mimeApps: modules/nixos/desktop), for the types their desktop entries declare:
    # Haruna for video, Gwenview for images, Okular for PDFs, KTorrent for torrents and magnet links
    {
      xdg.mimeApps.defaultApplications =
        lib.genAttrs [
          "video/mp4"
          "video/x-matroska"
          "video/mpeg"
          "video/ogg"
          "video/quicktime"
          "video/vnd.avi"
          "video/mp2t"
          "video/webm"
          "video/x-ms-wmv"
        ] (_: "org.kde.haruna.desktop")
        // lib.genAttrs [
          "image/avif"
          "image/bmp"
          "image/gif"
          "image/heif"
          "image/jpeg"
          "image/png"
          "image/svg+xml"
          "image/tiff"
          "image/webp"
        ] (_: "org.kde.gwenview.desktop")
        // lib.genAttrs [
          "application/x-bittorrent"
          "x-scheme-handler/magnet"
        ] (_: "org.kde.ktorrent.desktop");
    }
  ];
}
