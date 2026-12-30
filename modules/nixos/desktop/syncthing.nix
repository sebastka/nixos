{
  config,
  lib,
  ...
}:

# Syncthing on desktops, through the homelab's Syncthing server (homelab repo, k8s/applications/utils/syncthing), for
# the user who enables it on the desktops (services.syncthing: enable, user, group, dataDir, and settings.folders, in
# users/<user>/desktop.nix). Each desktop works on its local copy: a save is a local write, and Syncthing sends the
# change in the background a few seconds later.
#
# Hub and spokes: desktops share their folders only with the server, as an untrusted device. It stores them encrypted
# (with the password from desktop.sops.yaml), and passes them on to the other desktops, which decrypt them with the
# same password. Every folder gets that by default (below): a user only lists theirs.
let
  nixosConfig = config; # Also in the folders' submodule, whose config is the folder's
  cfg = config.services.syncthing;

  # The server's device ID (Actions > Show ID in its web UI, syncthing.talmox.hera.home.karlsen.fr). The server knows
  # each desktop by the device ID of its key (syncthing-cert and syncthing-key in the host's own sops file), declared
  # in its config.xml (homelab repo): it shares the folders with them in advance.
  serverDeviceId = "7Y3CMXX-T3O65K6-UGOSYV7-74N543F-2TIGEI5-HI7EGJM-UHYVNF4-7NE7DAP";
  server = "talmox";

  # Rebuildable or machine-local: not synced. **/ matches at any depth; (?d) lets Syncthing delete them when they
  # block a directory removal: a directory deleted or renamed on another desktop (e.g. a project with its
  # node_modules) would otherwise stay on this one, the folder out of sync. Add more as needed: it applies to every
  # folder (a single folder's: its own ignorePatterns, added after these and before lastPatterns).
  ignorePatterns = [
    "(?d).DS_Store"
    "(?d)Thumbs.db"
    "(?d)**/node_modules"
    "(?d)**/.venv"
    "(?d)**/venv"
    "(?d)**/__pycache__"
    "(?d)**/.direnv"
    "(?d)**/result"
    "(?d)**/result-*"
    "(?d)**/target"
    "(?d)**/.gradle" # Gradle's caches
    "(?d)**/coverage" # Test coverage reports
    "(?d)**/.pytest_cache"
    "(?d)**/.mypy_cache"
    "(?d)**/.ruff_cache"
    "(?d)**/.cache"
    "(?d)**/base/charts" # kustomize helmCharts caches (not YAML/charts, the chart sources)
    "(?d)**/overlays/*/charts"
    "(?d)**/.terraform"
    "(?d)**/tfplan" # OpenTofu's saved plans: each machine's own
    # Containers' local state (local-stacks): files owned by their (rootless Docker) users, unreadable. Not
    # rebuildable: never deleted by Syncthing (no (?d)), a directory holding it is left for a person to remove.
    "**/.persist"
  ];
  # Last, after the folders' own patterns too: Syncthing skips an ignored directory (no scan, no watch inside it) only
  # if no exception precedes its pattern, since one could re-include something below it. The first matching pattern
  # decides, so an exception only needs to precede the pattern it overrides: scripts named like a generated
  # directory, e.g. this repository's bin/build, which **/build would match too (patterns match files and directories
  # alike).
  lastPatterns = [
    "!**/bin/build"
    "(?d)**/build" # CMake, Gradle and JS/TS bundles' output (no repository tracks files in a build/)
  ];
in
{
  # Every folder's defaults: shared with the server only, encrypted there; ignore patterns, watcher and versioning
  options.services.syncthing.settings.folders = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        let
          # Files the user's home-manager writes into this folder (e.g. the .envrc of programs.direnv.directoryEnv):
          # each host makes its own, as links into its own Nix store. Synced, the hosts' links would replace each
          # other, and each switch would collide with them. "/" anchors a pattern at the folder's root.
          folder = lib.removePrefix "~/" config.path;
          homeFiles = lib.filter (file: file.enable) (
            lib.attrValues (nixosConfig.home-manager.users.${cfg.user}.home.file or { })
          );
          managed = map (file: "/" + lib.removePrefix "${folder}/" file.target) (
            lib.filter (file: lib.hasPrefix "${folder}/" file.target) homeFiles
          );
        in
        {
          config = {
            devices = lib.mkDefault [
              {
                name = server;
                encryptionPasswordFile = nixosConfig.sops.secrets."syncthing-encryption-password".path;
              }
            ];
            # First (mkBefore), a folder's own patterns after them, then lastPatterns (mkAfter)
            ignorePatterns = lib.mkMerge [
              (lib.mkBefore (managed ++ ignorePatterns))
              (lib.mkAfter lastPatterns)
            ];
            # A few seconds after the last change (default 10s): saves never wait on it
            fsWatcherEnabled = lib.mkDefault true;
            # The watcher misses files in directories created while it runs, e.g. new Git branches (.git/refs/heads/feat/):
            # find them within minutes, not at the hourly scan
            rescanIntervalS = lib.mkDefault 300;
            versioning = lib.mkDefault {
              type = "trashcan";
              params.cleanoutDays = "7";
            };
          };
        }
      )
    );
  };

  config = lib.mkIf cfg.enable {
    # The config directory's parent (~/.config), the user's, early at boot: the service's key copy (as root, install
    # -d) would otherwise create it as root on a new host, before home-manager, which then fails to write into it
    systemd.tmpfiles.rules = [ "d ${dirOf cfg.configDir} 0755 ${cfg.user} ${cfg.group} -" ];

    # Desktop-only secret (not readable by servers): the password the server's copies are encrypted with
    sops.secrets."syncthing-encryption-password" = {
      sopsFile = ../../../secrets/desktop.sops.yaml;
      owner = cfg.user;
    };

    # This desktop's identity (its device ID), fixed so the server can know it in advance. Readable by this host alone;
    # the service copies them into its configDir as root.
    sops.secrets."syncthing-cert".sopsFile =
      ../../../secrets + "/${config.networking.hostName}.sops.yaml";
    sops.secrets."syncthing-key".sopsFile =
      ../../../secrets + "/${config.networking.hostName}.sops.yaml";

    # One watch per directory: a folder like ~/Dev alone has tens of thousands
    boot.kernel.sysctl."fs.inotify.max_user_watches" = 1048576;

    services.syncthing = {
      cert = config.sops.secrets."syncthing-cert".path;
      key = config.sops.secrets."syncthing-key".path;
      openDefaultPorts = false; # Desktops connect out to the server only
      overrideDevices = true;
      overrideFolders = true;

      settings = {
        options = {
          # The server is known by address: no discovery servers, relays or UPnP
          globalAnnounceEnabled = false;
          localAnnounceEnabled = false;
          relaysEnabled = false;
          natEnabled = false;
          urAccepted = -1; # No usage reporting
        };

        devices.${server} = {
          id = serverDeviceId;
          # At home, helios answers with its LoadBalancer (192.168.2.14); elsewhere, public DNS gives the public IP,
          # which helios forwards to it (TCP and UDP 22000)
          addresses = [
            "tcp://sync.karlsen.fr:22000"
            "quic://sync.karlsen.fr:22000"
          ];
        };
      };
    };
  };
}
