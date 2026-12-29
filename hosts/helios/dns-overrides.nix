# Public names Unbound answers locally (./dns.nix, and the installer's ./installer.nix): no hairpin through the
# public IP.
let
  lan = import ./lan.nix;
in
{
  # Names served by the cluster's ingress (lan.vips.gatewayDefault)
  localOverrides = {
    "karlsen.fr" = {
      type = "transparent";
      names = [
        ""
        "auth"
        "autoconfig"
        "ca"
        "captcha"
        "git"
        "ldap"
        "mas"
        "matrix"
        "mta-sts"
        "openpgpkey"
        "www"
      ];
    };
    "karlsen.org" = {
      type = "transparent";
      names = [
        ""
        "www"
        "mta-sts"
      ];
    };
    "karlsen.app" = {
      type = "redirect"; # Every name
      names = [ "" ];
    };
  };

  # Names answered with another address than the ingress: a cluster service's own LoadBalancer, or the router (their
  # zones above are transparent: no local-zone of their own needed)
  serviceOverrides = {
    "sync.karlsen.fr" = lan.vips.syncthing; # Syncthing (TCP and QUIC 22000)
    "livekit.karlsen.fr" = lan.router; # LiveKit (./rtc): its nginx
    "livekit-jwt.karlsen.fr" = lan.router;
    # Not turn.karlsen.fr (coturn, ./rtc), on purpose: the LAN must reach it at the public IP, helios' own (no
    # hairpin NAT; ./firewall.nix accepts its ports from br0 too). At the router's LAN address, its STUN would report
    # LAN addresses and its relays could be allocated there, out of reach for peers on the internet. Its public record
    # is a CNAME to karlsen.fr: Unbound passes on the upstream answer's address, not the apex's local override above.
  };

  # Names the tailnet's clients (./tailscale.nix) resolve as the internet does, to the public IP, whatever the overrides
  # above say (./dns.nix: Unbound's tag "tailnet"). For pages using WebRTC with coturn (./rtc): Firefox sends STUN and
  # TURN from the address it reaches the page's server with. Through the subnet route, that is its tailnet address, which
  # gets no answer from the relay's public IP: no direct connections away from home with the tailnet on.
  #
  # With them, the CrowdSec captcha page of their domain: the bouncer verifies a challenge only from the address it
  # issued it for. Reaching the page over the internet but the captcha through the subnet route (helios' LAN address)
  # made every verification fail with an empty 403 (2026-12-29).
  tailnetPublicNames = [
    "texel.karlsen.app"
    "captcha.karlsen.app"
  ];

  fqdn = zone: name: if name == "" then "${zone}." else "${name}.${zone}.";
}
