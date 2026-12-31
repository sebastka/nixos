# Vim, the default editor for everyone (EDITOR and VISUAL), root and sudo included (sudo resets them; sudoedit still takes
# the user's). Users with Neovim (Home Manager's, modules/home/programs/neovim) get it instead; their Vim's settings:
# modules/home/programs/vim. No nano.
{
  programs.vim = {
    enable = true;
    defaultEditor = true;
  };
  environment.variables.VISUAL = "vim";
  programs.nano.enable = false;
}
