{
  config,
  lib,
  pkgs,
  ...
}:

# Real-time media for Matrix: LiveKit (MatrixRTC's SFU, for Element Call), lk-jwt-service (its tokens) and coturn
# (TURN for 1:1 calls). On the router, which has the public IP: no port forward, no address translation. Each in its
# systemd sandbox (the NixOS modules' hardening, and only the network interfaces it needs, below). coturn relays to
# no private address: its denied-peer-ip, and helios' output chain for its user (../firewall.nix), so it can't reach
# the LAN or helios' own services.
#
# LiveKit's API and lk-jwt-service listen on the LAN side only, for the cluster's Gateway (it terminates TLS:
# livekit.karlsen.fr, livekit-jwt.karlsen.fr). Media and TURN on the public IP (../firewall.nix).
#
# Secrets (secrets/helios.sops.yaml):
# - rtc-livekit-key: "lk-jwt-service: <secret>" (LiveKit's API key, shared with lk-jwt-service)
# - rtc-turn-secret: coturn's shared secret, also Synapse's turn_shared_secret (sebastka/homelab)
let
  lan = import ../lan.nix;
  ports = import ./ports.nix;
  wan = "enp1s0";
  helios = ../../../secrets/helios.sops.yaml;
in
{
  sops.secrets = {
    rtc-livekit-key = {
      sopsFile = helios;
      restartUnits = [
        "livekit.service"
        "lk-jwt-service.service"
      ];
    };
    rtc-turn-secret = {
      sopsFile = helios;
      restartUnits = [ "coturn.service" ];
    };
  };

  services.livekit = {
    enable = true;
    keyFile = config.sops.secrets.rtc-livekit-key.path;
    settings = {
      port = ports.livekit.api;
      bind_addresses = [ lan.router ];
      rtc = {
        tcp_port = ports.livekit.tcp;
        port_range_start = ports.livekit.udpStart;
        port_range_end = ports.livekit.udpEnd;
        use_external_ip = false; # The public IP is helios' own
        interfaces.includes = [ wan ]; # Its candidates: the public IP only, also for LAN clients
      };
      room.auto_create = false; # Created by lk-jwt-service only, for the full-access homeservers' users
      turn.enabled = false; # coturn below, and ICE over TCP for clients without UDP
    };
  };

  services.lk-jwt-service = {
    enable = true;
    livekitUrl = "wss://livekit.karlsen.fr";
    keyFile = config.sops.secrets.rtc-livekit-key.path;
    port = ports.jwt;
  };
  systemd.services.lk-jwt-service.environment = {
    LIVEKIT_JWT_BIND = lib.mkForce "${lan.router}:${toString ports.jwt}";
    LIVEKIT_FULL_ACCESS_HOMESERVERS = "karlsen.fr"; # Only its users may create rooms; others may join them
  };

  # TURN for 1:1 calls (Synapse's turn_uris, with its shared secret): UDP and TCP, no TLS (443 is the Gateway's; the
  # media is end-to-end encrypted anyway)
  services.coturn = {
    enable = true;
    realm = "turn.karlsen.fr";
    use-auth-secret = true;
    static-auth-secret-file = "/run/credentials/coturn.service/turn-secret";
    listening-port = ports.turn.port;
    min-port = ports.turn.relayStart;
    max-port = ports.turn.relayEnd;
    no-tls = true;
    no-dtls = true;
    no-tcp-relay = true;
    no-cli = true;
    extraConfig = ''
      fingerprint
      no-multicast-peers
      no-software-attribute
      stale-nonce=600
      user-quota=12
      total-quota=100
      denied-peer-ip=0.0.0.0-0.255.255.255
      denied-peer-ip=10.0.0.0-10.255.255.255
      denied-peer-ip=100.64.0.0-100.127.255.255
      denied-peer-ip=127.0.0.0-127.255.255.255
      denied-peer-ip=169.254.0.0-169.254.255.255
      denied-peer-ip=172.16.0.0-172.31.255.255
      denied-peer-ip=192.0.0.0-192.0.0.255
      denied-peer-ip=192.0.2.0-192.0.2.255
      denied-peer-ip=192.168.0.0-192.168.255.255
      denied-peer-ip=198.18.0.0-198.19.255.255
      denied-peer-ip=198.51.100.0-198.51.100.255
      denied-peer-ip=203.0.113.0-203.0.113.255
      denied-peer-ip=224.0.0.0-255.255.255.255
      denied-peer-ip=::-ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff
    '';
  };
  # The secret through systemd (read as root): its preStart, which reads it, runs as turnserver
  systemd.services.coturn.serviceConfig.LoadCredential = [
    "turn-secret:${config.sops.secrets.rtc-turn-secret.path}"
  ];

  # Not the tailnet: the WAN (clients, other homeservers), the LAN (the Gateway, LAN clients) and loopback (DNS)
  systemd.services.livekit.serviceConfig.RestrictNetworkInterfaces = [
    "lo"
    wan
    "br0"
  ];
  systemd.services.lk-jwt-service.serviceConfig.RestrictNetworkInterfaces = [
    "lo"
    wan
    "br0"
  ];
  systemd.services.coturn.serviceConfig.RestrictNetworkInterfaces = [
    "lo"
    wan
    "br0"
  ];

  # The WAN's address (the ISP's DHCP: dynamic) is what LiveKit and coturn advertise, read at their start: restarted
  # when it changes
  systemd.services.rtc-wan-address = {
    description = "Restart LiveKit and coturn when the WAN's address changes";
    path = [
      pkgs.iproute2
      pkgs.jq
    ];
    serviceConfig.Type = "oneshot";
    script = ''
      ip=$(ip -4 -j addr show dev ${wan} scope global | jq -r 'first(.[].addr_info[].local) // empty')
      [ -n "$ip" ] || exit 0
      f=/run/rtc-wan-address
      if [ -f "$f" ] && [ "$(cat "$f")" != "$ip" ]; then
        systemctl try-restart livekit.service coturn.service
      fi
      echo "$ip" > "$f"
    '';
  };
  systemd.timers.rtc-wan-address = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "1min";
    };
  };
}
