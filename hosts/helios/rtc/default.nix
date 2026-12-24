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
# - rtc-turn-secret-texel: coturn's second shared secret, Texel's alone (sebastka/homelab: TEXEL_TURN_SECRET, for its
#   netplay's direct connections): revoked or rotated without touching Matrix's. coturn accepts a login signed with
#   either secret.
# - rtc-jwt-registration: lk-jwt-service's application service registration (YAML), the same file as Synapse's
#   (sebastka/homelab: synapse-appservices)
let
  ports = import ./ports.nix;
  wan = "enp1s0";
  # The WAN's current IPv4 address (the ISP's DHCP: it may change), empty without one
  currentWanAddress =
    "${pkgs.iproute2}/bin/ip -4 -j addr show dev ${wan} scope global"
    + " | ${pkgs.jq}/bin/jq -r 'first(.[].addr_info[].local) // empty'";
  # The LAN's (br0's) address, the router's
  lanAddress = lib.head (
    lib.splitString "/" (lib.head config.systemd.network.networks."20-br0".address)
  );
  # The WAN's IPv4 address, against the one LiveKit and coturn started with (/run/rtc-wan-address): --note records it
  # (at their start), otherwise they are restarted when it differs
  wanAddress = pkgs.writeShellScript "rtc-wan-address" ''
    current=$(${currentWanAddress})
    if [ "''${1:-}" = --note ]; then
      echo "$current" > /run/rtc-wan-address
    elif [ -n "$current" ] && [ "$current" != "$(cat /run/rtc-wan-address 2>/dev/null)" ]; then
      systemctl try-restart livekit.service coturn.service
    fi
  '';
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
    rtc-turn-secret-texel = {
      sopsFile = helios;
      restartUnits = [ "coturn.service" ];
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
        # TCP 3478, TLS 5349): each gets a short-lived credential signed with coturn's secret. Its relays reach LiveKit at the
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
          {
            host = "turn.karlsen.fr";
            port = ports.turn.tls;
            protocol = "tls";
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

  # TURN/TLS's certificate, of its own (DNS-01 as ../acme.nix's), read through systemd (below)
  security.acme.certs."turn.karlsen.fr" = {
    inherit (config.security.acme.certs."karlsen.fr") dnsProvider dnsResolver credentialFiles;
    keyType = "ec384";
    reloadServices = [ "coturn.service" ]; # A restart: it reads the certificate at its start only
  };

  # TURN for 1:1 calls (Synapse's turn_uris, with its shared secret), LiveKit's fallback, and Texel's netplay (with a
  # secret of its own, below): UDP, TCP and TLS. TLS 1.3
  # with its 256-bit ciphers; its key exchange OpenSSL's default, ML-KEM-768 hybrid first but not required (coturn's
  # ec-curve-name takes one classical curve only, and browsers' WebRTC may not offer ML-KEM). No DTLS (off by default):
  # no client uses it. No admin CLI either (off by default).
  services.coturn = {
    enable = true;
    realm = "turn.karlsen.fr";
    use-auth-secret = true;
    static-auth-secret-file = "/run/credentials/coturn.service/turn-secret";
    listening-port = ports.turn.port;
    min-port = ports.turn.relayStart;
    max-port = ports.turn.relayEnd;
    tls-listening-port = ports.turn.tls;
    cert = "/run/credentials/coturn.service/cert.pem";
    pkey = "/run/credentials/coturn.service/key.pem";
    no-tcp-relay = true;
    extraConfig = ''
      # Texel's secret, besides static-auth-secret-file's (Matrix's): coturn keeps every static-auth-secret line. A
      # placeholder, replaced at the start (systemd.services.coturn.preStart, below): never in the store
      static-auth-secret=#static-auth-secret-texel#
      no-tlsv1_2
      cipher-list=TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256
      fingerprint
      no-multicast-peers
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
      # No IPv6 range: coturn matches each against every IPv4 peer too (all would be denied). IPv6 peers: none, by
      # helios' output chain (../firewall.nix)
    '';
  };
  # The secrets and certificate through systemd (read as root): its preStart, which reads the secrets, runs as turnserver
  systemd.services.coturn = {
    # After the module's, which writes the configuration and puts static-auth-secret-file's in it: Texel's the same way
    # Then its addresses: the LAN's and the WAN's, the WAN's for relaying too (not loopback, the tailnet or IPv6: no
    # client comes through them). The WAN's as at its start: restarted when it changes (rtc-wan-address, below). The
    # WAN without one yet: the LAN's alone, and relays where coturn finds them, until that restart
    preStart = lib.mkAfter ''
      ${pkgs.replace-secret}/bin/replace-secret \
        "#static-auth-secret-texel#" \
        /run/credentials/coturn.service/turn-secret-texel \
        /run/coturn/turnserver.cfg
      echo "listening-ip=${lanAddress}" >> /run/coturn/turnserver.cfg
      wan=$(${currentWanAddress})
      if [ -n "$wan" ]; then
        printf 'listening-ip=%s\nrelay-ip=%s\n' "$wan" "$wan" >> /run/coturn/turnserver.cfg
      fi
    '';
    serviceConfig.LoadCredential = [
      "turn-secret:${config.sops.secrets.rtc-turn-secret.path}"
      "turn-secret-texel:${config.sops.secrets.rtc-turn-secret-texel.path}"
      "cert.pem:${config.security.acme.certs."turn.karlsen.fr".directory}/fullchain.pem"
      "key.pem:${config.security.acme.certs."turn.karlsen.fr".directory}/key.pem"
    ];
    # The certificate (self-signed until Let's Encrypt's arrives) must exist
    wants = [ "acme-turn.karlsen.fr.service" ];
    after = [ "acme-turn.karlsen.fr.service" ];
  };

  # Each service restricted to its network interfaces, started once they exist: systemd resolves their names at the
  # service's start, and ignores those missing then (br0 and tailscale0 come up during boot). Not the tailnet: the WAN
  # (clients), the LAN (its clients) and loopback (DNS, nginx). nginx: the tailnet too (its clients get the router's
  # address, ../dns-overrides.nix), only to proxy to localhost. A module of its own (merged with the definitions above).
  imports = [
    {
      systemd.services =
        let
          restrictTo =
            interfaces:
            let
              devices = map (interface: "sys-subsystem-net-devices-${interface}.device") interfaces;
            in
            {
              wants = devices;
              after = devices;
              serviceConfig.RestrictNetworkInterfaces = [ "lo" ] ++ interfaces;
            };
          # The WAN's address too (the ISP's DHCP, ../acme.nix), which they advertise or bind, read at their start; noted
          # for rtc-wan-address (below)
          withWanAddress =
            service:
            lib.mkMerge [
              service
              {
                wants = [ "wan-online.service" ];
                after = [ "wan-online.service" ];
                serviceConfig.ExecStartPre = [ "+${wanAddress} --note" ];
              }
            ];
        in
        {
          livekit = withWanAddress (restrictTo [
            wan
            "br0"
          ]);
          coturn = withWanAddress (restrictTo [
            wan
            "br0"
          ]);
          lk-jwt-service = restrictTo [
            wan
            "br0"
          ];
          nginx = restrictTo [
            wan
            "br0"
            "tailscale0"
          ];

          # LiveKit and coturn restarted when the WAN's address differs from the one they started with: it changed, or
          # they started without one (the WAN still down after wan-online's timeout)
          rtc-wan-address = {
            description = "Restart LiveKit and coturn when the WAN's address changes";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = wanAddress;
            };
          };
        };
    }
  ];
  systemd.timers.rtc-wan-address = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "1min";
    };
  };
}
