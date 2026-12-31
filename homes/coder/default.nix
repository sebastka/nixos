# The home of Coder's workspaces (homelab repo: k8s/applications/dev/coder, templates/kubernetes): bash with the desktops' prompt and tools (Starship, direnv, Neovim, Git...), without what needs a desktop (GnuPG, the YubiKeys' SSH, secrets, KDE).
# Standalone Home Manager on Ubuntu with single-user Nix, applied by each workspace on start: nix run github:sebastka/nixos#homeConfigurations.coder.activationPackage
{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ../../modules/home/environment
    ../../modules/home/programs/direnv
    ../../modules/home/programs/git
    ../../modules/home/programs/htop
    ../../modules/home/programs/neovim
    ../../modules/home/programs/readline
    ../../modules/home/programs/shell # The desktops' aliases
    ../../modules/home/programs/starship
    ../../modules/home/programs/vim
  ];

  home.username = "coder";
  home.homeDirectory = "/home/coder";
  home.stateVersion = "26.11";

  programs.home-manager.enable = true;
  xdg.enable = true;
  home.preferXdgDirectories = true;
  targets.genericLinux.enable = true; # Not NixOS: Nix's profile and data directories in the session
  targets.genericLinux.gpu.enable = false; # No GPU in the workspaces: no driver check (and its sudo hint) on each start

  # System-wide on the desktops (modules/nixos/common)
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    PAGER = "less";
    NIXPKGS_ALLOW_UNFREE = "1"; # Unfree packages for flakes too, with --impure (below)
  };

  # bash, the image's login shell (the desktops' zsh isn't worth it here). Starship and direnv hook into it themselves.
  # The shared ll (../../modules/home/programs/shell), with colors: the image isn't NixOS, whose ls alias adds them on
  # the desktops
  home.shellAliases.ll = lib.mkForce "ls -alhvN --group-directories-first --color=auto";

  programs.bash = {
    enable = true;
    historyFile = "${config.xdg.stateHome}/bash/history";
    historyControl = [
      "ignoredups"
      "ignorespace"
    ];
    # Nix's environment (PATH, NIX_PROFILES...): the installer leaves the shell's files alone (--no-modify-profile).
    # Before .bashrc's interactive check: Coder's scripts and code-server's terminals load it too.
    bashrcExtra = ''
      if [ -e "$HOME/.nix-profile/etc/profile.d/nix.sh" ]; then
        . "$HOME/.nix-profile/etc/profile.d/nix.sh"
      fi
    '';
  };

  # GitHub over HTTPS, with the workspace's token, not the desktops' SSH (their YubiKeys' key)
  programs.git.settings.url = lib.mkForce { };

  # Single-user Nix (installed by the template, no daemon): flakes, as on the desktops. No build sandbox: it needs user
  # namespaces, which the workspace's restricted pod doesn't get.
  nix.package = pkgs.nix;
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    sandbox = false;
  };

  # Unfree packages, as on the desktops: this profile's own (flake.nix), and nix-shell's and nix-env's
  # (config.nix). Flakes' (nix shell/run nixpkgs#...): NIXPKGS_ALLOW_UNFREE, above, with --impure.
  xdg.configFile."nixpkgs/config.nix".text = "{ allowUnfree = true; }";

  # nix-ide's formatter (code-server's nix.formatterPath)
  home.packages = [ pkgs.nixfmt ];
}
