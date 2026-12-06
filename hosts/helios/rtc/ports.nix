# Ports of the real-time media services (./default.nix), opened by ../firewall.nix
{
  livekit = {
    api = 7880; # Signalling (WebSocket) and its API, plain HTTP on localhost: behind nginx (https)
    tcp = 7881; # ICE over TCP, for clients without UDP
    # Media (UDP): one port per connection (each participant's). Not LiveKit's single-port mode (udp_port): the NixOS
    # module always sets this range, which disables it.
    udpStart = 50000;
    udpEnd = 50099;
  };
  jwt = 8090; # lk-jwt-service (MatrixRTC's tokens), plain HTTP on localhost: behind nginx (https). 8080: Stork's agent
  # nginx: TLS for both above (livekit.karlsen.fr, livekit-jwt.karlsen.fr). Not 443: forwarded to the cluster's Gateway
  https = 7443;
  turn = {
    port = 3478; # coturn: STUN and TURN, UDP and TCP
    tls = 5349; # coturn: TURN over TLS (TCP), for networks that block 3478 but let TLS out. Not 443: the Gateway's
    # Relayed media (UDP): one port per allocation
    relayStart = 49152;
    relayEnd = 49251;
  };
}
