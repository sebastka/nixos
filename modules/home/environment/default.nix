{ config, ... }:

{
  # The pager, for shells and graphical apps alike (session variables also go to systemd's environment.d), on the hosts
  # and in Coder's workspaces. The editor: Neovim's (modules/home/programs/neovim), else Vim (modules/nixos/common).
  # Kept through sudo: env_keep in modules/nixos/common.
  home.sessionVariables.PAGER = "less";

  # Not set, as their defaults already apply: FCEDIT, SYSTEMD_EDITOR (EDITOR), SYSTEMD_PAGER (PAGER),
  # GCC_COLORS (GCC's default colors), LS_COLORS (ls' built-in colors), CLICOLOR (BSD ls only). Never TERM:
  # forcing it breaks terminals that announce better capabilities.

  # make: one job per CPU (evaluated by the shell at login, so right on every host)
  home.sessionVariables.MAKEFLAGS = "-j$(nproc)";
}
