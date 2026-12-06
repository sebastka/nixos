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
# LiveKit's API and lk-jwt-service listen on localhost, behind nginx: TLS on its own port (./ports.nix), with its own
# certificate, for livekit.karlsen.fr and livekit-jwt.karlsen.fr. The LAN reaches them at the router's address
# (../dns-overrides.nix). Media and TURN on the public IP (../firewall.nix).
#
# Secrets (secrets/helios.sops.yaml):
# - rtc-livekit-key: "lk-jwt-service: <secret>" (LiveKit's API key, shared with lk-jwt-service)
# - rtc-turn-secret: coturn's shared secret, also Synapse's turn_shared_secret (sebastka/homelab), and LiveKit's for the
#   credentials it hands out (rtc.turn_servers)
# - rtc-jwt-registration: lk-jwt-service's application service registration (YAML), the same file as Synapse's
#   (sebastka/homelab: synapse-appservices)
let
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
      restartUnits = [
        "coturn.service"
        "livekit.service"
      ];
    };
    rtc-jwt-registration = {
      sopsFile = helios;
      restartUnits = [ "lk-jwt-service.service" ];
    };
  };

  services.livekit = {
    enable = true;
    keyFile = config.sops.secrets.rtc-livekit-key.path;
    settings = {
      port = ports.livekit.api;
      bind_addresses = [ "127.0.0.1" ];
      rtc = {
        tcp_port = ports.livekit.tcp;
        port_range_start = ports.livekit.udpStart;
        port_range_end = ports.livekit.udpEnd;
        use_external_ip = false; # The public IP is helios' own
        interfaces.includes = [ wan ]; # Its candidates: the public IP only, also for LAN clients
        # coturn below as the fallback, for clients whose network lets neither the media range nor 7881 out (UDP or
        # TCP 3478): each gets a short-lived credential signed with coturn's secret. Its relays reach LiveKit at the
        # public IP, helios' own (coturn's denied-peer-ip and helios' output chain only refuse private addresses).
        turn_servers = [
          {
            host = "turn.karlsen.fr";
            port = ports.turn.port;
            protocol = "udp";
            secret_file = "/run/credentials/livekit.service/turn-secret";
          }
          {
            host = "turn.karlsen.fr";
            port = ports.turn.port;
            protocol = "tcp";
            secret_file = "/run/credentials/livekit.service/turn-secret";
          }
        ];
      };
      room.auto_create = false; # Created by lk-jwt-service only, for karlsen.fr's users
      turn.enabled = false; # coturn instead (rtc.turn_servers)
      # Participants joining and leaving, for lk-jwt-service's delayed leave events (MSC4140): a call's membership
      # removed when a client vanishes. Signed with this key, lk-jwt-service's (rtc-livekit-key).
      webhook = {
        api_key = "lk-jwt-service";
        urls = [ "http://127.0.0.1:${toString ports.jwt}/sfu_webhook" ];
      };
    };
  };

  services.lk-jwt-service = {
    enable = true;
    livekitUrl = "wss://livekit.karlsen.fr:${toString ports.https}";
    keyFile = config.sops.secrets.rtc-livekit-key.path;
    port = ports.jwt;
  };
  # An application service of karlsen.fr's Synapse (MSC4195): Synapse forwards its clients' token requests
  # (/rtc/livekit, MSC4512) here through nginx, and vouches for room membership (MSC4502). Running without is
  # deprecated. It reaches Synapse through karlsen.fr's .well-known (Unbound: the cluster's ingress).
  systemd.services.lk-jwt-service.environment = {
    LIVEKIT_JWT_BIND = lib.mkForce "127.0.0.1:${toString ports.jwt}";
    LIVEKIT_HS_SERVER_NAME = "karlsen.fr";
    LIVEKIT_AS_REGISTRATION_FILE = "/run/credentials/lk-jwt-service.service/registration";
    # Only its users may create rooms; others may join them. Also what lets the legacy endpoints (/sfu/get,
    # /get_token: older clients, through livekit_service_url) check room membership: karlsen.fr alone
    LIVEKIT_FULL_ACCESS_HOMESERVERS = "karlsen.fr";
  };
  systemd.services.lk-jwt-service.serviceConfig.LoadCredential = [
    "registration:${config.sops.secrets.rtc-jwt-registration.path}"
  ];
  systemd.services.livekit.serviceConfig.LoadCredential = [
    "turn-secret:${config.sops.secrets.rtc-turn-secret.path}"
  ];

  # Both names on one certificate of their own (Let's Encrypt, DNS-01 as ../acme.nix's): not the wildcard, whose key
  # Unbound holds
  security.acme.certs."livekit.karlsen.fr" = {
    extraDomainNames = [ "livekit-jwt.karlsen.fr" ];
    inherit (config.security.acme.certs."karlsen.fr") dnsProvider dnsResolver credentialFiles;
    group = config.services.nginx.group;
    keyType = "ec384";
  };

  services.nginx = {
    enable = true;
    recommendedProxySettings = true;
    # Post-quantum and strongest only, no fallback (not recommendedTlsSettings): TLS 1.3, its 256-bit ciphers, and the
    # ML-KEM-768 hybrid key exchange. No HTTP/3: LiveKit's signalling, a WebSocket, can't use it.
    sslProtocols = "TLSv1.3";
    sslCiphers = null; # TLS 1.2's: Ciphersuites below
    appendHttpConfig = ''
      ssl_conf_command Groups X25519MLKEM768;
      ssl_conf_command Ciphersuites TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256;
      ssl_session_cache shared:SSL:10m;
      ssl_session_timeout 1d;
      ssl_session_tickets off;

      # Per client: the token requests, and LiveKit's (its signalling WebSocket is a single request)
      limit_req_zone $binary_remote_addr zone=rtc:10m rate=5r/s;
      limit_req_status 429;
    '';
    virtualHosts =
      let
        listen = [
          {
            addr = "0.0.0.0";
            port = ports.https;
            ssl = true;
          }
        ];
        proxy = port: {
          inherit listen;
          onlySSL = true;
          useACMEHost = "livekit.karlsen.fr";
          locations."/" = {
            proxyPass = "http://127.0.0.1:${toString port}";
            proxyWebsockets = true;
            extraConfig = "limit_req zone=rtc burst=20 nodelay;";
          };
        };
      in
      {
        "livekit.karlsen.fr" = proxy ports.livekit.api;
        "livekit-jwt.karlsen.fr" = proxy ports.jwt;
        # Any other name: the handshake refused
        "_" = {
          inherit listen;
          default = true;
          rejectSSL = true;
        };
      };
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
      # IPv6's special ranges, not all of IPv6: such a range also covers every IPv4 peer (as ::ffff:a.b.c.d)
      denied-peer-ip=::-::1
      denied-peer-ip=64:ff9b::-64:ff9b::ffff:ffff
      denied-peer-ip=64:ff9b:1::-64:ff9b:1:ffff:ffff:ffff:ffff:ffff
      denied-peer-ip=100::-100::ffff:ffff:ffff:ffff
      denied-peer-ip=2001::-2001:1ff:ffff:ffff:ffff:ffff:ffff:ffff
      denied-peer-ip=2001:db8::-2001:db8:ffff:ffff:ffff:ffff:ffff:ffff
      denied-peer-ip=2002::-2002:ffff:ffff:ffff:ffff:ffff:ffff:ffff
      denied-peer-ip=fc00::-fdff:ffff:ffff:ffff:ffff:ffff:ffff:ffff
      denied-peer-ip=fe80::-febf:ffff:ffff:ffff:ffff:ffff:ffff:ffff
    '';
  };
  # The secret through systemd (read as root): its preStart, which reads it, runs as turnserver
  systemd.services.coturn.serviceConfig.LoadCredential = [
    "turn-secret:${config.sops.secrets.rtc-turn-secret.path}"
  ];

  # Not the tailnet: the WAN (clients), the LAN (its clients) and loopback (DNS, nginx). nginx: the tailnet too (its
  # clients get the router's address, ../dns-overrides.nix), only to proxy to localhost.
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
  systemd.services.nginx.serviceConfig.RestrictNetworkInterfaces = [
    "lo"
    wan
    "br0"
    "tailscale0"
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
