{ config, pkgs, ... }:

# Podman, the desktops' container engine, for every user: daemonless and rootless, with builds (`podman build`),
# compose (`podman compose`), pods (`podman pod`, `podman kube play` with Kubernetes YAML) and Quadlet (containers as
# systemd user units, from ~/.config/containers/systemd; its generator comes with the package). Images and containers
# in ~/.local/share/containers, per user (subordinate UIDs/GIDs: autoSubUidGidRange). Rootless Docker (./docker.nix)
# remains for what hasn't moved to Podman yet: `docker` stays Docker (no dockerCompat, no Docker socket).
{
  virtualisation.podman.enable = true;
  environment.systemPackages = [ pkgs.podman-compose ]; # `podman compose`'s provider

  # The host as Docker's containers see it (./docker.nix): host.containers.internal is the host's own 169.254.1.2, for
  # the services bound to it; its loopback stays closed. Not pasta's default, which translates that address to the
  # host's LAN address (services listening there, so on the network).
  virtualisation.containers.containersConf.settings = {
    containers.host_containers_internal_ip = config.environment.sessionVariables.CONTAINER_HOST_ADDRESS;
    engine.compose_warning_logs = false; # Not "Executing external compose provider…" at every `podman compose`
    network.pasta_options = [
      "--map-guest-addr"
      "none"
    ];
  };
}
