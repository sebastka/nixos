{ config, lib, ... }:

{
  home.activation.createZshDirs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p ${config.xdg.cacheHome}/zsh
  '';

  programs.zsh = {
    enable = true;
    dotDir = "${config.xdg.configHome}/zsh";
    completionInit = "autoload -U compinit && compinit -d ${config.xdg.cacheHome}/zsh/zcompdump-$ZSH_VERSION";
    # Emacs key bindings (Ctrl+A, Ctrl+E, Ctrl+R...). Otherwise vi's: zsh picks them itself when $EDITOR or $VISUAL
    # contains "vi" (nvim, modules/nixos/common).
    defaultKeymap = "emacs";
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    history = {
      size = 100000; # Lines in memory; also saved to the file (`save` defaults to `size`)
      path = "${config.xdg.stateHome}/zsh/history";
      share = true; # Share history between open shells, written as soon as a command runs
      extended = true; # Save timestamps (implied by `share`, explicit here): `history -i` shows them
      ignoreDups = true; # Skip a command identical to the previous one
      expireDuplicatesFirst = true; # When the history is full, drop duplicates before unique commands
      ignoreSpace = true; # Commands starting with a space are not saved (e.g. with a secret inline)
    };
  };
}
