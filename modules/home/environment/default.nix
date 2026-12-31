{ config, ... }:

{
  # The pager, for shells and graphical apps alike (session variables also go to systemd's environment.d), on the hosts
  # and in Coder's workspaces. The editor: Neovim's (modules/home/programs/neovim), else Vim (modules/nixos/common/vim.nix).
  home.sessionVariables.PAGER = "less";

  # Unfree packages on the command line, as in the systems (modules/nixos/common, which also sets the variable for
  # everyone, root included): nix-shell's and nix-env's (config.nix, or the variable), and flakes' (nix shell/run
  # nixpkgs#..., with --impure: the variable)
  home.sessionVariables.NIXPKGS_ALLOW_UNFREE = "1";
  xdg.configFile."nixpkgs/config.nix".text = "{ allowUnfree = true; }";

  # Not set, as their defaults already apply: FCEDIT, SYSTEMD_EDITOR (EDITOR), SYSTEMD_PAGER (PAGER),
  # GCC_COLORS (GCC's default colors), LS_COLORS (ls' built-in colors), CLICOLOR (BSD ls only). Never TERM:
  # forcing it breaks terminals that announce better capabilities.

  # make: one job per CPU (evaluated by the shell at login, so right on every host)
  home.sessionVariables.MAKEFLAGS = "-j$(nproc)";
}
