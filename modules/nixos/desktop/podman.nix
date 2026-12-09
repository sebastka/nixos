{ config, ... }:

# Podman alongside rootless Docker (./docker.nix), for every user of the desktops: daemonless and rootless, for pods
# (`podman pod`, `podman kube play` with Kubernetes YAML) and Quadlet (containers as systemd user units, from
# ~/.config/containers/systemd; its generator comes with the package). Images and containers in
# ~/.local/share/containers, per user (the same subordinate UIDs/GIDs as Docker's). `docker` stays Docker (no
# dockerCompat, no Docker socket): builds and compose with it.
{
  virtualisation.podman.enable = true;

  # The host as Docker's containers see it (./docker.nix): host.containers.internal is the host's own 169.254.1.2, for
  # the services bound to it; its loopback stays closed. Not pasta's default, which translates that address to the
  # host's LAN address (services listening there, so on the network).
  virtualisation.containers.containersConf.settings = {
    containers.host_containers_internal_ip = config.environment.sessionVariables.CONTAINER_HOST_ADDRESS;
    network.pasta_options = [
      "--map-guest-addr"
      "none"
    ];
  };
}
