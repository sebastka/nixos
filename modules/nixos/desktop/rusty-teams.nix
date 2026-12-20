{
  lib,
  pkgs,
  self,
  ...
}:

# Rusty Teams (the flake's input rusty-teams: a native Microsoft Teams client, third-party), in a bubblewrap sandbox
# (nixpak): it holds a work account, and its Linux sign-in runs the Teams web app in a browser it drives
# (docs/decisions/0003 upstream). That browser is nixpkgs' Chromium, inside the same sandbox, found on PATH: not the
# host's. Upstream's Flatpak instead lets it start the host's browser (flatpak-spawn --host, any command outside).
#
# Home: a private one (~/.local/share/nixpak/rusty-teams/home) over $HOME, with ~/Downloads only: everything it writes
# stays there (its profile, rusty-teams-chrome, among it). Runtime directory: a private one too, with the Wayland,
# PipeWire and PulseAudio sockets only. D-Bus through xdg-dbus-proxy: notifications, the tray, and the desktop portals
# (links open in the host's browser, file dialogs, screen sharing), not the keyring (its CalDAV passwords only) nor
# anything else. Devices: the GPU and cameras (calls). Network: all of it.
let
  system = pkgs.stdenv.hostPlatform.system;
  mkNixPak = self.inputs.nixpak.lib.nixpak {
    inherit lib pkgs;
  };
  sandboxed = mkNixPak {
    config =
      { sloth, ... }:
      let
        runtimeDir = sloth.env "XDG_RUNTIME_DIR";
        socket =
          name:
          sloth.concat [
            runtimeDir
            "/"
            name
          ];
      in
      {
        app = {
          package = self.inputs.rusty-teams.packages.${system}.default;
          binPath = "bin/teams";
        };
        flatpak.appId = "io.github.danieldaeschle.RustyTeams"; # Its Flatpak's: the portals see it as that app

        gpu.enable = true; # The host's drivers (/run/opengl-driver)
        fonts.enable = true;
        locale.enable = true;
        etc.sslCertificates.enable = true;

        dbus.policies = {
          "org.freedesktop.DBus" = "talk";
          "org.freedesktop.Notifications" = "talk";
          "org.kde.StatusNotifierWatcher" = "talk";
          "org.kde.StatusNotifierItem-*" = "own";
          "org.freedesktop.portal.*" = "talk";
        };

        bubblewrap = {
          network = true;
          # In order: the private home and runtime directory first, then what is passed into them
          bind.rw = [
            [
              (sloth.mkdir (sloth.concat' sloth.homeDir "/.local/share/nixpak/rusty-teams/home"))
              sloth.homeDir
            ]
            [
              (sloth.mkdir (sloth.concat' runtimeDir "/nixpak-rusty-teams"))
              runtimeDir
            ]
            (sloth.concat' sloth.homeDir "/Downloads")
            (socket "pipewire-0")
            (socket "pulse/native")
          ];
          bind.ro = [
            (socket (sloth.envOr "WAYLAND_DISPLAY" "wayland-0"))
            "/etc/localtime"
            "/etc/machine-id"
            "/sys/devices/platform" # The GPU where it isn't a PCI device (nixpak's GPU module: PCI only), boreas'
          ];
          bind.dev = map (n: "/dev/video${toString n}") (lib.range 0 9); # Cameras: those present
          # Its sign-in browser, found by name on PATH (chromium), and what its launcher scripts call
          env.PATH = lib.makeBinPath [
            pkgs.chromium
            pkgs.coreutils
          ];
        };
      };
  };
in
{
  environment.systemPackages = [ sandboxed.config.env ];
}
