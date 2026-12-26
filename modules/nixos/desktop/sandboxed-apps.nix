{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  self,
  ...
}:

# Apps that handle untrusted content, each in a bubblewrap sandbox (nixpak): what they open or receive can't reach the
# rest of the home.
#
# What they all get (base, below):
#  - Home: a private one (~/.local/share/nixpak/<name>/home) over $HOME: everything they write stays there, except
#    what each one binds back (its data, ~/Downloads).
#  - Runtime directory: a private one too, with the Wayland socket and the document portal's view for the app
#    (doc/by-app/<app ID>, as Flatpak does): the files picked in the portal's dialogs, or dropped onto the app.
#  - D-Bus through xdg-dbus-proxy: notifications, the tray, and the desktop portals (links open in the host's browser,
#    file dialogs, screen sharing), not the keyring nor anything else. The portals see each app as its Flatpak app ID.
#  - The GPU (the host's drivers), fonts, locales, TLS certificates.
let
  system = pkgs.stdenv.hostPlatform.system;
  mkNixPak = self.inputs.nixpak.lib.nixpak {
    inherit lib pkgs;
  };

  base =
    name: appId:
    { sloth, ... }:
    let
      runtimeDir = sloth.env "XDG_RUNTIME_DIR";
    in
    {
      flatpak.appId = appId;

      gpu.enable = true;
      fonts.enable = true;
      locale.enable = true;
      etc.sslCertificates.enable = true;

      dbus.policies = {
        "org.freedesktop.DBus" = "talk";
        "org.freedesktop.Notifications" = "talk";
        "org.kde.StatusNotifierWatcher" = "talk";
        "org.freedesktop.portal.*" = "talk";
        # Its app ID's names, as Flatpak allows (apps register under them: GApplication, single instance...)
        ${appId} = "own";
        "${appId}.*" = "own";
      }
      # The tray: its icons' names, org.kde.StatusNotifierItem-<PID>-<n>, the app being PID 2 in its sandbox (no
      # wildcards but whole components in xdg-dbus-proxy's names)
      // lib.genAttrs (map (n: "org.kde.StatusNotifierItem-2-${toString n}") (lib.range 1 4)) (_: "own");

      bubblewrap = {
        # In order: the private home and runtime directory first (before each app's binds too), then what is passed
        # into them
        bind.rw = lib.mkBefore [
          [
            (sloth.mkdir (sloth.concat' sloth.homeDir "/.local/share/nixpak/${name}/home"))
            sloth.homeDir
          ]
          [
            (sloth.mkdir (sloth.concat' runtimeDir "/nixpak-${name}"))
            runtimeDir
          ]
          [
            (sloth.concat' runtimeDir "/doc/by-app/${appId}")
            (sloth.concat' runtimeDir "/doc")
          ]
          (sloth.concat' sloth.homeDir "/Downloads")
        ];
        bind.ro = [
          (sloth.concat [
            runtimeDir
            "/"
            (sloth.envOr "WAYLAND_DISPLAY" "wayland-0")
          ])
          "/etc/localtime"
          "/etc/machine-id"
          "/etc/passwd" # Users' names and homes (no passwords: /etc/shadow)
          "/etc/group"
          "/sys/devices/platform" # The GPU where it isn't a PCI device (nixpak's GPU module: PCI only), boreas'
        ];
        # No X server (Wayland only, Euro-Office aside): the session's DISPLAY made apps that prefer X11 when it's
        # set (WordCraft, for files dropped from the file manager) fail to start
        env.DISPLAY = lib.mkDefault "";
      };
    };

  # Audio and video calls: PipeWire and PulseAudio, cameras (those present)
  calls =
    { sloth, ... }:
    {
      bubblewrap = {
        bind.rw = [
          (sloth.concat' (sloth.env "XDG_RUNTIME_DIR") "/pipewire-0")
          (sloth.concat' (sloth.env "XDG_RUNTIME_DIR") "/pulse/native")
        ];
        bind.dev = map (n: "/dev/video${toString n}") (lib.range 0 9);
      };
    };

  # Rusty Teams (the flake's input rusty-teams: a native Microsoft Teams client, third-party): it holds a work account,
  # and its Linux sign-in runs the Teams web app in a browser it drives (docs/decisions/0003 upstream). That browser is
  # nixpkgs' Chromium, inside the same sandbox, found on PATH: not the host's. Upstream's Flatpak instead lets it start
  # the host's browser (flatpak-spawn --host, any command outside). Its profile (rusty-teams-chrome among it) stays in
  # its private home.
  rustyTeams = mkNixPak {
    config =
      { sloth, ... }:
      {
        imports = [
          (base "rusty-teams" "io.github.danieldaeschle.RustyTeams") # Its Flatpak's app ID
          calls
        ];
        app = {
          # Its browser in its own sandbox, not on the host: it takes any /.flatpak-info (nixpak's, for the portals) for
          # its Flatpak, where it finds and starts the host's browsers through flatpak-spawn --host
          package = self.inputs.rusty-teams.packages.${system}.default.overrideAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              substituteInPlace crates/browser/src/host.rs \
                --replace-fail 'const FLATPAK_INFO: &str = "/.flatpak-info";' \
                               'const FLATPAK_INFO: &str = "/nonexistent/.flatpak-info";'
            '';
            # Its flake sets MACOSX_DEPLOYMENT_TARGET to "" off macOS, which rustc can't parse when its third-party
            # licenses (postInstall: cargo metadata for every platform, macOS included) ask it about macOS. Remove
            # once its flake no longer sets it
            preInstall = (old.preInstall or "") + ''
              unset MACOSX_DEPLOYMENT_TARGET
            '';
          });
          binPath = "bin/teams";
        };
        bubblewrap = {
          network = true;

          tmpfs = [ "/tmp" ]; # Chromium's: its profile's lock (a socket directory), aborting without it. Not in base: mounted after the binds, it would hide /tmp/.X11-unix (Euro-Office's)
          bind.dev = map (n: "/dev/hidraw${toString n}") (lib.range 0 31); # Security keys (YubiKeys), for the sign-in: the HID devices present at its start (only FIDO keys' are the user's, by udev's uaccess; keyboards' are root's), found by Chromium through udev
          bind.ro = [
            "/sys/class/hidraw"
            "/run/udev/data"
          ];
          # Its sign-in browser, found by name on PATH (chromium), and what its launcher scripts call
          env.PATH = lib.makeBinPath [
            pkgs.chromium
            pkgs.coreutils
          ];
        };
      };
  };

  # Telegram Desktop: native code (Qt, FFmpeg, its own decoders) on media and files from anyone. Its data
  # (~/.local/share/TelegramDesktop: the session, the cache) bound back, its downloads in ~/Downloads (Telegram
  # Desktop). Files to send: through the portal's dialog, or dropped onto it.
  telegram = mkNixPak {
    config =
      { sloth, ... }:
      {
        imports = [
          (base "telegram" "org.telegram.desktop") # Its Flatpak's app ID, its desktop file's name
          calls
        ];
        # Self-contained, moves fast (stable lags a release behind). Started directly, not through D-Bus activation
        # (its desktop file's DBusActivatable, its D-Bus service): the session bus kept activations pending from the
        # sandbox, Telegram never starting again until the next login. A second start, a tg:// link: handed to the
        # running one through its own socket
        app.package =
          let
            telegram = pkgs-unstable.telegram-desktop;
          in
          pkgs.symlinkJoin {
            inherit (telegram) name meta;
            paths = [ telegram ];
            postBuild = ''
              rm -r $out/share/dbus-1
              desktop=$out/share/applications/org.telegram.desktop.desktop
              cp --remove-destination $(readlink $desktop) $desktop
              substituteInPlace $desktop --replace-fail 'DBusActivatable=true' 'DBusActivatable=false'
            '';
          };
        dbus.policies = {
          "org.freedesktop.ScreenSaver" = "talk"; # No screen lock while a video plays
          "org.mpris.MediaPlayer2.tdesktop" = "own"; # Media controls (voice messages, music)
        };
        bubblewrap = {
          network = true;
          bind.rw = [ (sloth.concat' sloth.homeDir "/.local/share/TelegramDesktop") ];
          # Its app ID, from there in a Flatpak (/.flatpak-info): its desktop file's name (badges), its name on D-Bus
          env.FLATPAK_ID = "org.telegram.desktop";
        };
      };
  };

  # Euro-Office (pkgs/eurooffice-desktopeditors, already a FHS environment, its own bubblewrap nested in this one):
  # documents from anyone, in a large C++ code base with a Chromium (CEF). No network: a document can't send anything
  # anywhere (its links open in the host's browser, through the portal). Files: ~/Documents and ~/Downloads, anything
  # else through the portal's dialogs (KDE's on Plasma) or dropped onto it; not opened from elsewhere (Dolphin, Open
  # with) out of those two. Its settings and recent files (~/.config/euro-office, ~/.local/share/euro-office) bound
  # back. Printing: CUPS' socket. Display: X11 (XWayland) too, which it uses on Wayland unless told otherwise.
  eurooffice = mkNixPak {
    config =
      { sloth, ... }:
      {
        imports = [ (base "eurooffice" "nl.euro_office.DesktopEditors") ];
        app.package = pkgs.callPackage ../../../pkgs/eurooffice-desktopeditors {
          fonts = config.fonts.packages;
        };
        flatpak.desktopFile = "euro-office-euro-office.desktop"; # Renamed to the app ID's
        bubblewrap = {
          network = false;
          sockets = {
            x11 = true;
            pulse = true; # Audio and video in presentations
          };
          env.DISPLAY = sloth.env "DISPLAY"; # Its X server (base: none)
          bind.rw = [
            (sloth.concat' sloth.homeDir "/Documents")
            (sloth.concat' sloth.homeDir "/.config/euro-office")
            (sloth.concat' sloth.homeDir "/.local/share/euro-office")
          ];
          bind.ro = [
            (sloth.concat' sloth.homeDir "/.config/user-dirs.dirs") # Where ~/Documents... are
            "/run/cups/cups.sock"
          ];
        };
      };
  };

  # ArtCraft's apps (PdfCraft, WordCraft, GridCraft: PDF, word processor, spreadsheet, in Rust), the default apps for
  # their documents (modules/nixos/desktop): documents from anyone. No network (only their update checks use it): a
  # document can't send anything anywhere (its links open in the host's browser, through the portal). Files:
  # ~/Documents and ~/Downloads, Thunderbird's opened attachments (read-only), anything else through the portal's
  # dialogs or dropped onto them; not opened from elsewhere (Dolphin, Open with) out of those. Printing: CUPS' commands
  # (lp, lpstat) and socket. Their CLIs (<name>-cli) stay outside: run by hand, on any path.
  craft =
    name:
    mkNixPak {
      config =
        { sloth, ... }:
        {
          imports = [ (base name "ai.storyteller.${name}") ]; # Their Flatpaks' app IDs, their desktop files' names
          app = {
            package = pkgs-unstable.${name}; # Move fast (stable lags releases behind)
            binPath = "bin/${name}";
          };
          bubblewrap = {
            network = false;
            bind.rw = [
              (sloth.concat' sloth.homeDir "/Documents")
              # Their /tmp: a private one, a directory rather than a tmpfs (mounted after the binds, it would hide
              # Thunderbird's, below)
              [
                (sloth.mkdir (sloth.concat' (sloth.env "XDG_RUNTIME_DIR") "/nixpak-${name}-tmp"))
                "/tmp"
              ]
            ];
            bind.ro = [
              # Thunderbird's attachments, opened from it: saved there, then passed by path
              (sloth.concat [
                "/tmp/mozilla_"
                (sloth.env "USER")
                "0"
              ])
              (sloth.concat' sloth.homeDir "/.config/user-dirs.dirs") # Where ~/Documents... are
              "/run/cups/cups.sock"
            ];
            env = {
              PATH = lib.makeBinPath [
                pkgs.cups # lp, lpstat
                pkgs.xdg-utils # xdg-open: links, through the portal (below)
              ];
              NIXOS_XDG_OPEN_USE_PORTAL = "1";
            };
          };
        };
    };

  # Ladybird: a new, independent browser engine (not Chromium's, Gecko's or WebKit's), pre-alpha, on any website: young
  # code, its own process sandboxing limited on Linux. nixpkgs builds a snapshot of its main branch (no releases yet);
  # stable's, cached (unstable's isn't). Network, sound (PulseAudio); its profile (bookmarks, cookies...) in its private
  # home, its downloads in ~/Downloads (base). Its helpers (WebContent, RequestServer...) in the same sandbox, their IPC
  # sockets in its private runtime directory.
  ladybird = mkNixPak {
    config =
      { sloth, ... }:
      {
        imports = [ (base "ladybird" "org.ladybird.Ladybird") ]; # Its desktop file's name
        app = {
          # Its running instance (another launch hands it its URLs) found by a PID file and a socket in its runtime
          # directory, both left behind when it doesn't exit cleanly (a crash, the OOM killer). The PID there is 2,
          # its own in every sandbox: it took itself for that instance, connected to the dead socket, and quit, until
          # the next login. Both removed first when nothing listens on that socket.
          package = pkgs.symlinkJoin {
            inherit (pkgs.ladybird) name meta;
            paths = [ pkgs.ladybird ];
            postBuild = ''
              rm $out/bin/Ladybird
              cat > $out/bin/Ladybird <<'EOF'
              #!${pkgs.runtimeShell}
              for socket in "$XDG_RUNTIME_DIR"/Ladybird/Profiles/*/Ladybird.socket; do
                [ -S "$socket" ] || continue
                if ! ${pkgs.socat}/bin/socat -u OPEN:/dev/null UNIX-CONNECT:"$socket" 2>/dev/null; then
                  rm -f "$socket" "''${socket%/*}/Ladybird.pid"
                fi
              done
              exec ${pkgs.ladybird}/bin/Ladybird "$@"
              EOF
              chmod +x $out/bin/Ladybird
            '';
          };
          binPath = "bin/Ladybird";
        };
        bubblewrap = {
          network = true;
          sockets.pulse = true;
          tmpfs = [ "/tmp" ]; # Its own (no X11 socket there to hide: Wayland only)
        };
      };
  };
in
{
  environment.systemPackages =
    map (app: app.config.env) [
      rustyTeams
      telegram
      eurooffice
      ladybird
    ]
    ++ map (name: (craft name).config.env) [
      "pdfcraft"
      "wordcraft"
      "gridcraft"
    ];
}
