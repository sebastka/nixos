{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.direnv;

  # export NAME=value, or the output of a command run when entering the directory (direnv reports a failure)
  exportLine =
    name: value:
    if lib.isString value then
      "export ${name}=${lib.escapeShellArg value}"
    else
      ''if _value="$(${value.command})"; then export ${name}="$_value"; else log_error ${lib.escapeShellArg "${name}: command failed: ${value.command}"}; fi'';
in
{
  # programs.direnv.directoryEnv."<directory, relative to ~>" = { NAME = "value"; NAME.command = "..."; }: its .envrc
  # exports them, for every project below too (source_up_if_exists below). Generated, so trusted without `direnv allow`.
  options.programs.direnv.directoryEnv = lib.mkOption {
    type =
      with lib.types;
      attrsOf (
        attrsOf (
          either str (submodule {
            options.command = lib.mkOption {
              type = str;
              description = "Command whose output is the value, run when entering the directory.";
            };
          })
        )
      );
    default = { };
    example = {
      "Dev/Work" = {
        DIGITALOCEAN_CONTEXT = "work";
        TOKEN.command = "secret-tool lookup service example";
      };
    };
    description = "Environment variables of a directory and its subdirectories (a generated .envrc).";
  };

  config = {
    programs.direnv = {
      enable = true;
      nix-direnv.enable = true;
      # With upstream's unreleased fix: a cached load touches the watched .direnv/flake-profile-*.rc, so every other
      # shell (and VS Code's direnv) in the directory reloads, in turn. nixpkgs' package on the patched source, since
      # resholve builds from its src.
      nix-direnv.package = pkgs.callPackage "${pkgs.path}/pkgs/by-name/ni/nix-direnv/package.nix" {
        fetchFromGitHub =
          args:
          pkgs.applyPatches {
            name = "nix-direnv-source";
            src = pkgs.fetchFromGitHub args;
            patches = [
              (pkgs.fetchpatch {
                name = "nix-direnv-dont-refresh-gcroots.patch"; # https://github.com/nix-community/nix-direnv/pull/790
                url = "https://github.com/nix-community/nix-direnv/commit/8c7ebb294d997bc1720ddf3f7ee9ed27c290a0e6.patch";
                includes = [ "direnvrc" ];
                hash = "sha256-nhIKPK3Mw6y3Ef5c0M51Pm1IAyeWPm1qeA++UXUfbY4=";
              })
            ];
          };
      };
      # Before each .envrc: the next .envrc above it, if any (e.g. ~/Dev/Work/.envrc for every work project), so
      # projects get it without committing source_up. The project's own .envrc runs after, and can override it.
      stdlib = ''
        source_up_if_exists
      '';
      config.whitelist.exact = lib.mapAttrsToList (
        directory: _: "${config.home.homeDirectory}/${directory}/.envrc"
      ) cfg.directoryEnv;
    };

    # direnv's hook also runs on each directory change, but not during completion: some completions cd in a subshell
    # (ssh hosts: `$(cd ~/.ssh; …)`), and its "direnv: unloading" would break the line being edited. Before each
    # prompt, and on `cd dir && command`, as before.
    programs.zsh.initContent = lib.mkIf cfg.enableZshIntegration (
      lib.mkAfter ''
        _direnv_chpwd() { [[ -n $WIDGET ]] || _direnv_hook; }
        chpwd_functions=(''${chpwd_functions:#_direnv_hook} _direnv_chpwd)
      ''
    );

    home.file = lib.mapAttrs' (
      directory: variables:
      lib.nameValuePair "${directory}/.envrc" {
        text =
          lib.concatLines (lib.mapAttrsToList exportLine variables)
          + lib.optionalString (lib.any (value: !lib.isString value) (
            lib.attrValues variables
          )) "unset _value\n";
      }
    ) cfg.directoryEnv;
  };
}
