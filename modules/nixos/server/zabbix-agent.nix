{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  ...
}:

# Zabbix agent, monitored by the Zabbix server in the cluster (from the former Ansible role). Servers only.
# Agent 2 (zabbix_agent2, Go, with built-in plugins: SMART, systemd...), through NixOS's agent module: the package
# links zabbix_agentd to it, and the module leaves out what agent 2 refuses (ListenIP at its default). Zabbix 7.4,
# the server's version (sebastka/homelab: k8s/infrastructure/monitoring/zabbix): from unstable, whose patch releases
# follow the server's (stable lags behind). Its config keys differ a little from the classic agent's:
# zabbix_agent2.conf in the package.
let
  smartctl = "${pkgs.smartmontools}/bin/smartctl";

  lan = import ../../../hosts/helios/lan.nix;
  zabbixServer = lan.vips.zabbixServer; # Zabbix server VIP: the active checks' target
in
{
  # Where the passive checks come from, also for the host's firewall (hosts/<host>/firewall.nix). A list: a host adds
  # its own (hosts/file: inside the cluster, the server's pod connects with its pod address).
  options.services.zabbixAgent.passiveSources = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Addresses or CIDRs allowed to run passive checks (the agent's Server).";
  };

  config = {
    # From outside the cluster, the server's node (Cilium masquerades its pods' connections to their node's IP): its
    # VIP and every node (allowed in hosts/helios/firewall.nix too)
    services.zabbixAgent.passiveSources = [
      zabbixServer
    ]
    ++ map (host: lan.hosts.${host}.ip) lan.clusterNodes;

    services.zabbixAgent = {
      enable = true;
      package = pkgs-unstable.zabbix74.agent2;
      server = builtins.concatStringsSep "," config.services.zabbixAgent.passiveSources; # Passive checks
      # Logs to the journal (LogType=console, set by the module; Ansible had system, i.e. syslog)
      settings = {
        ServerActive = zabbixServer; # Active checks
        Hostname = config.networking.fqdnOrHostName; # e.g. hermes.home.karlsen.fr, as in Zabbix
        # Autoregistration: the server's action "NixOS servers" (Alerts > Actions > Autoregistration actions) adds any
        # agent whose metadata contains "nixos", in group Linux servers with template "Linux by Zabbix agent active".
        # Sent with the active checks' first contact, so a new server appears in Zabbix without being added by hand.
        HostMetadata = "nixos";
        "Plugins.SystemRun.LogRemoteCommands" = 1; # system.run (denied by default)
        # SMART plugin (template "SMART by Zabbix agent 2"): it always runs `sudo -n <Path> ...`, so smartctl as root
        # through the rule below
        "Plugins.Smart.Path" = smartctl;
        # No StartAgents (agent 2 has none): it serves passive checks with goroutines, not a pool of processes
      };
    };

    # smartctl as root for the agent's user, that command alone and without a password (sudo -n: never prompts). Any
    # arguments: the plugin picks them (--scan, -a --json /dev/...), and smartctl can't run anything else.
    security.sudo.extraRules = [
      {
        users = [ "zabbix-agent" ];
        commands = [
          {
            command = smartctl;
            options = [ "NOPASSWD" ];
          }
        ];
      }
    ];

    # Once the network is up: started earlier, its active checks fail ("Network is unreachable") until their next
    # retry
    systemd.services.zabbix-agent = {
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
    };
  };
}
