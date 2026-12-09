# Podman alongside rootless Docker (./docker.nix), for every user of the desktops: daemonless and rootless, for pods
# (`podman pod`, `podman kube play` with Kubernetes YAML) and Quadlet (containers as systemd user units, from
# ~/.config/containers/systemd; its generator comes with the package). Images and containers in
# ~/.local/share/containers, per user (the same subordinate UIDs/GIDs as Docker's). `docker` stays Docker (no
# dockerCompat, no Docker socket): builds and compose with it.
{
  virtualisation.podman.enable = true;
}
