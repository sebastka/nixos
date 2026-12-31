{ config, ... }:

# bash, for its interactive shells besides the login shell (zsh, ../zsh): nix develop, nix-shell, scripts' subshells.
# As zsh: its history in $XDG_STATE_HOME, the same aliases (../shell). Its files stay in the home
# (~/.bashrc, ~/.profile, ~/.bash_profile): bash has no equivalent of zsh's ZDOTDIR.
{
  programs.bash = {
    enable = true;
    historyFile = "${config.xdg.stateHome}/bash/history";
    historySize = 100000; # Lines in memory
    historyFileSize = 100000; # Lines kept in the file
    historyControl = [
      "ignoredups" # Skip a command identical to the previous one
      "ignorespace" # Commands starting with a space are not saved (e.g. with a secret inline)
    ];
    # Timestamps saved in the file (as zsh's extended history): `history` shows them. Each command written as soon as
    # it runs (as zsh's shared history; bash reads others' only at its start).
    initExtra = ''
      HISTTIMEFORMAT='%F %T '
      PROMPT_COMMAND="history -a''${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
    '';
  };
}
