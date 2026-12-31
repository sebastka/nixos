{
  pkgs,
  pkgs-unstable,
  config,
  lib,
  ...
}:

let
  longhorn-cli = pkgs.callPackage ../../../../pkgs/longhorn-cli { };
  helm = pkgs.callPackage ../../../../pkgs/helm { };
  argocd = pkgs.callPackage ../../../../pkgs/argocd { };
  kubeseal = pkgs.callPackage ../../../../pkgs/kubeseal { };
  kube-capacity = pkgs.callPackage ../../../../pkgs/kube-capacity { };
  cilium-cli = pkgs.callPackage ../../../../pkgs/cilium-cli { };
  awscli2 = pkgs.callPackage ../../../../pkgs/awscli2 { };
  stripe-cli = pkgs.callPackage ../../../../pkgs/stripe-cli { };
  mailcore-cli = pkgs.callPackage ../../../../pkgs/mailcore-cli { };
  ripstack = pkgs.callPackage ../../../../pkgs/ripstack { };
  domeneshop-cli = pkgs.callPackage ../../../../pkgs/domeneshop-cli { };
  bitwarden-cli = pkgs.callPackage ../../../../pkgs/bitwarden-cli { };
  bws = pkgs.callPackage ../../../../pkgs/bws { };
  coder = pkgs.callPackage ../../../../pkgs/coder { };
  talosctl = pkgs.callPackage ../../../../pkgs/talosctl { };
  kubectl = pkgs.callPackage ../../../../pkgs/kubectl { };
  topf = pkgs.callPackage ../../../../pkgs/topf { };
  ansible-lint = pkgs.callPackage ../../../../pkgs/ansible-lint { inherit pkgs-unstable; };
  # A Python package (ansible-lint uses it): its command only
  yamllint = pkgs-unstable.python3Packages.toPythonApplication (
    pkgs.callPackage ../../../../pkgs/yamllint { inherit pkgs-unstable; }
  );
in

{
  home.packages = [
    # Kubernetes
    kubectl # The clusters' Kubernetes version (pkgs/kubectl: nixpkgs' lags its releases)
    helm
    pkgs.k9s
    argocd
    pkgs-unstable.kustomize
    pkgs-unstable.kubecolor
    kubeseal
    kube-capacity
    pkgs.velero
    cilium-cli
    pkgs-unstable.egctl
    talosctl # The cluster's Talos version (pkgs/talosctl: nixpkgs' lags its releases)
    pkgs-unstable.kubevirt # virtctl (KubeVirt's VMs)
    topf
    longhorn-cli
    pkgs.cmctl
    pkgs.kyverno
    pkgs.kubectl-validate
    pkgs.kubelogin-oidc
    pkgs.hubble
    pkgs.cri-tools

    # Container images
    pkgs.skopeo # Inspect, copy and verify images in registries
    pkgs.cosign # Sign and verify images (Sigstore)

    # Infrastructure as code
    pkgs-unstable.opentofu
    pkgs-unstable.tofu-ls # Its language server (editors)

    # Configuration management
    pkgs-unstable.ansible # ansible-core and its collections bundle (community.general...): recent, as ansible-lint

    # Cloud
    awscli2
    pkgs.doctl
    pkgs-unstable.cf # Cloudflare's CLI (the whole API, Wrangler's successor): in beta, moves fast
    pkgs.rclone # Cloud storage (S3, Drive...): sync, copy, mount
    stripe-cli
    mailcore-cli
    ripstack # Fjordmail's ipstack cache: its client (ripstack lookup, ripstack check)

    # CI/CD
    pkgs.gh
    coder # coder.karlsen.app's workspaces (coder login https://coder.karlsen.app)
    pkgs.act
    pkgs-unstable.renovate # Also renovate-config-validator (renovate.json). Released daily: unstable is the closest
    pkgs-unstable.attic-client # Its config: below

    # Linting
    pkgs.shellcheck
    yamllint # Its latest release (pkgs/yamllint)
    ansible-lint # Its latest release (pkgs/ansible-lint), on unstable's Ansible (above)

    # DNS
    pkgs.drill
    pkgs.cli53
    domeneshop-cli

    # Identity
    pkgs-unstable.zitadel-tools

    # Security
    config.programs.cscli.package # cscli: its profiles (CSCLI_CONFIG), modules/home/programs/cscli

    # Secrets & encryption
    pkgs.sops
    pkgs.age
    bitwarden-cli # bw: Bitwarden password manager
    bws # Bitwarden Secrets Manager
  ];

  # Attic's client: our binary cache (pithos, attic.karlsen.app), as the default server. Its token in a file of its own,
  # once per machine, not in this repository; this config, read-only, replaces `attic login`:
  #   install -m 600 /dev/null ~/.config/attic/karlsen.token
  #   kubectl -n attic exec deploy/attic -- atticadm make-token -f /etc/attic/server.toml --sub "$USER-$(hostname)" \
  #     --validity 1y --pull pithos --push pithos > ~/.config/attic/karlsen.token
  # Then `attic push karlsen:pithos <path>`. A token can't be revoked alone (only by changing the server's signing key,
  # which revokes them all): one year, that cache, no deletion.
  xdg.configFile."attic/config.toml" = {
    source = (pkgs.formats.toml { }).generate "attic-config.toml" {
      default-server = "karlsen";
      servers.karlsen = {
        endpoint = "https://attic.karlsen.app";
        token-file = "${config.xdg.configHome}/attic/karlsen.token";
      };
    };
    force = true; # Over the one `attic login` writes, if it ran
  };

  # No version check by OpenTofu (Terraform's checkpoint), which writes ~/.terraform.d: updates come from Nix
  home.sessionVariables.CHECKPOINT_DISABLE = "1";

  # The OpenTofu VS Code extension (modules/home/programs/vscode) runs our tofu-ls and tofu instead of its bundled
  # language server (as the coding agents' extensions, modules/home/programs/coding-agents)
  programs.vscode.profiles.default.userSettings = lib.mkIf config.programs.vscode.enable {
    "opentofu.languageServer.path" = lib.getExe pkgs-unstable.tofu-ls;
    "opentofu.languageServer.tofu.path" = lib.getExe pkgs-unstable.opentofu;
  };

  # zsh completions not provided by the packages themselves (pkgs/ generate theirs at build time)
  programs.zsh.initContent = ''
    # `k` alias: kubecolor's completion file only registers kubectl
    compdef kubecolor=kubectl

    # tofu (`tf` alias) and aws only provide bash-style completion
    autoload -U +X bashcompinit && bashcompinit
    complete -o nospace -C ${lib.getExe pkgs-unstable.opentofu} tofu
    complete -C ${awscli2}/bin/aws_completer aws

    # bw can't generate its completion at build time (pkgs/bitwarden-cli): load it on first use
    _bw() { unfunction _bw; eval "$(${lib.getExe bitwarden-cli} completion --shell zsh 2>/dev/null)"; _bw "$@"; }
    compdef _bw bw
  '';

  xdg.configFile."kube/rc.yaml".text = ''
    # https://kubernetes.io/docs/reference/kubectl/kuberc/#suggested-defaults
    ---
    apiVersion: kubectl.config.k8s.io/v1beta1
    kind: Preference
    credentialPluginPolicy: Allowlist
    credentialPluginAllowlist: [{command: kubectl-oidc_login},{command: doctl},{command: topf-kube-credential}]
    defaults:
      - {command: apply,  options: [{name: server-side, default: 'true'}]}  # (1) default server-side apply
      # - {command: delete, options: [{name: interactive, default: 'true'}]}  # (2) default interactive deletion
    aliases:
      - {name: klogs, command: logs,     appendArgs: [--tail=50, --follow]}
      - {name: gn,    command: get,      appendArgs: [nodes, --output=wide]}
      - {name: dn,    command: describe, appendArgs: [nodes, --output=wide]}
      - {name: gp,    command: get,      appendArgs: [pods, --output=wide]}
      - {name: dp,    command: describe, appendArgs: [pods, --output=wide]}
      - {name: gd,    command: get,      appendArgs: [deployments, --output=wide]}
      - {name: dd,    command: describe, appendArgs: [deployments, --output=wide]}
      - {name: gs,    command: get,      appendArgs: [services, --output=wide]}
      - {name: ds,    command: describe, appendArgs: [services, --output=wide]}
  '';
}
