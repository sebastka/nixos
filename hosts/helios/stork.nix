{ config, pkgs, ... }:

# ISC Stork's agent: Kea's DHCP for the Stork server in the cluster (stork.talmox.hera.home.karlsen.fr, homelab repo:
# k8s/infrastructure/monitoring/stork). Not on Debian's helios. The agent finds Kea through its processes (hence
# CAP_SYS_PTRACE) and their configuration: Kea's HTTP control socket and its credentials (below).
#
# Registration, once: the agent registers with the server at its first start (its certificates then kept in
# /var/lib/stork-agent). Approve it in Stork's web interface: Services > Machines > Unauthorized, helios.
let
  lan = import ./lan.nix;
  stork-agent = pkgs.callPackage ../../pkgs/isc-stork-agent { };
in
{
  environment.systemPackages = [ stork-agent ]; # stork-agent register..., man stork-agent

  systemd.services.stork-agent = {
    description = "ISC Stork Agent";
    documentation = [ "man:stork-agent(8)" ];
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [
      "network-online.target"
      "kea-dhcp4-server.service"
      "unbound.service" # Its server's name, through helios' own resolver (./dns.nix)
    ];
    environment = {
      # For the Stork server (from the cluster's nodes: ./firewall.nix)
      STORK_AGENT_HOST = lan.router;
      STORK_AGENT_PORT = "8080";
      # And Kea's statistics for VictoriaMetrics (./monitoring.nix)
      STORK_AGENT_PROMETHEUS_KEA_EXPORTER_ADDRESS = lan.router;
      STORK_AGENT_PROMETHEUS_KEA_EXPORTER_PORT = "9547";
      STORK_AGENT_SERVER_URL = "https://stork.talmox.hera.home.karlsen.fr";
      CLICOLOR = "false";
    };
    serviceConfig = {
      ExecStart = "${stork-agent}/bin/stork-agent";
      ExecReload = "kill -HUP $MAINPID";
      Restart = "on-failure";
      # Not 100 ms (systemd's default): a switch restarting the resolver (Unbound) left its server's name unresolvable for
      # a few seconds, and 5 immediate failures hit the start limit, stopping it for good (2026-11-29)
      RestartSec = "10s";
      DynamicUser = true;
      StateDirectory = "stork-agent"; # /var/lib/stork-agent: its certificates
      WorkingDirectory = "/var/lib/stork-agent";
      SupplementaryGroups = [ "kea-api" ]; # Kea's API credentials (below)
      AmbientCapabilities = [ "CAP_SYS_PTRACE" ]; # To read Kea's processes
      CapabilityBoundingSet = [ "CAP_SYS_PTRACE" ];
    };
  };

  # Kea's API, for this agent only (not on the installer, without secrets: ./installer.nix), local only. Kea 3's own
  # HTTP socket, instead of the control agent (deprecated) in front of a unix socket: one the agent can't use anyway, in
  # /run/kea (Kea's dynamic user only), which it also looks for under Kea's install prefix (the Nix store).
  # Basic authentication: Kea refuses an HTTP socket without it (or TLS), and credentials in clear text here. One file,
  # "user:password". The agent reads them through Kea's configuration (the first user starting with "stork").
  services.kea.dhcp4.settings.control-sockets = [
    {
      socket-type = "http";
      socket-address = "127.0.0.1";
      socket-port = 8001;
      authentication = {
        type = "basic";
        realm = "kea-dhcp4";
        directory = dirOf config.sops.templates.kea-api-credentials.path;
        clients = [ { password-file = baseNameOf config.sops.templates.kea-api-credentials.path; } ];
      };
    }
  ];

  # The API's credentials, readable by Kea and the agent, both dynamic users: through this group
  users.groups.kea-api = { };
  sops.secrets.kea-stork-api-password.sopsFile = ../../secrets/helios.sops.yaml;
  sops.templates.kea-api-credentials = {
    content = "stork-api:${config.sops.placeholder.kea-stork-api-password}";
    group = "kea-api";
    mode = "0440";
  };
  systemd.services.kea-dhcp4-server.serviceConfig.SupplementaryGroups = [ "kea-api" ];
}
