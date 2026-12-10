# NixOS

[![CI](https://github.com/sebastka/nixos/actions/workflows/ci.yaml/badge.svg)](https://github.com/sebastka/nixos/actions/workflows/ci.yaml)
[![Update dependencies](https://github.com/sebastka/nixos/actions/workflows/update.yaml/badge.svg)](https://github.com/sebastka/nixos/actions/workflows/update.yaml)

NixOS configuration (flake) for my machines, with home-manager for the user environment, sops-nix for secrets and Yubikeys for disk unlocking, SSH and signing.

## Hosts

| Host | Hardware | Role | Disk and boot |
|---|---|---|---|
| `geras` | Dell XPS 15 7590 (x86_64) | Desktop (KDE Plasma) | LUKS, unlocked by the Yubikey (FIDO2); Secure Boot; `/` on tmpfs, its state in `/persist` (impermanence) |
| `zeus` | Tower: Gigabyte X570 AORUS XTREME, Ryzen 9 5950X, Radeon RX 6800 XT (x86_64) | Desktop (KDE Plasma), dual boot with Windows | LUKS, unlocked by the TPM; Secure Boot; `/` on tmpfs, its state in `/persist` (impermanence) |
| `boreas` | MacBook Pro 14" 2021, M1 Pro (j314s; aarch64, Asahi) | Desktop (KDE Plasma), dual boot with macOS | LUKS, unlocked by the Yubikey (FIDO2); `/` on tmpfs, its state in `/persist` (impermanence) |
| `helios` | Protectli FW6: i5-8250U, 16 GB, 6x I211 (x86_64) | Router: NAT and firewall (with the homelab's CrowdSec decisions), DHCP (Kea, with the Stork agent), DNS (Unbound, NSD), Tailscale subnet router, wake-on-LAN | Not encrypted (no TPM, unattended boots); legacy BIOS; `/` on tmpfs, its state in `/persist` (impermanence) |
| `file` | KubeVirt VM on hera, in the homelab cluster (x86_64) | Server: NFS (hera's passed-through NVMe), off-site backups (Kopia, to Hetzner) | `/` on tmpfs, its state in `/persist` (impermanence); disk image on hera's NVMe; UEFI |

The servers (`helios`, `file`) also run the Zabbix agent, send metrics and logs to the homelab, and upgrade themselves nightly (see Automation).

Each host's install steps are at the top of its `hosts/<host>/default.nix`.

## Layout

```
flake.nix              Inputs, hosts (nixosConfigurations), pkgs/ as packages and checks, devShell
hosts/<host>/          Per-host configuration (hardware, disko, impermanence; helios: the router's services)
modules/nixos/
  common/              Every host: nix, boot, locale and keyboard, sops-nix, users (email and picture), OpenSSH server
  desktop/             Desktops: PipeWire, NetworkManager (Wi-Fi from sops), GnuPG (also the SSH agent), Tailscale,
                       Bluetooth, Xbox controllers, rootless Docker, Syncthing, fonts; apps for every user (Firefox,
                       Thunderbird, Chromium, Telegram, Element, Euro-Office, Tern), their default apps (mimeapps.list)
                       and their user config (coding agents, Node, ops tools, VS Code)
  plasma/, gnome/,     The desktop environment, one per host: KDE Plasma (no Flatpak, Kate, Dolphin, KTorrent;
  cinnamon/            Haruna, Gwenview and Okular as default viewers, Tailscale in the network applet: plasma-nm-ts),
                       GNOME (with GNOME Classic) or Cinnamon
  server/              Servers: systemd-networkd, resolved, Zabbix agent, SMART monitoring (smartd), unattended
                       upgrades
  secure-boot.nix      Lanzaboote with our own keys (geras, zeus; helios boots legacy BIOS, without it)
  home-manager/        home-manager integration, modules shared by every user
modules/home/          home-manager modules: zsh, starship, git, gpg, ssh, neovim, vim, htop, readline, direnv, XDG,
                       bw, bws, cscli, web apps (programs.webApps), and the desktop ones (coding agents, Node, ops,
                       VS Code, Dolphin; Zed, currently disabled)
users/<user>/          User account; home.nix (every host: identities in keys/ and ssh/, git, GnuPG, scripts),
                       desktop.nix, work.nix and tern.nix (desktops), assets/ (config files)
pkgs/                  Packages not in nixpkgs, or newer than it, updated nightly: mostly upstream release
                       binaries (both architectures); from source: gnupg-freepg (GnuPG 2.5 with FreePG's patches),
                       kwi (KDE's new terminal) and libghostty-vt (its terminal library)
secrets/               sops-encrypted secrets (see Secrets)
bin/                   install-host, install-age-key, build, update, update-pkgs, import-tern-closure (CI),
                       keyring-export and keyring-import (in the PATH with direnv: .envrc)
.github/               CI, nightly updates, Dependabot
```

## Usage

The repository includes a development shell with the tools to work on it (`sops`, `age`, `sbctl`, `nixfmt`, `shellcheck`, `yamllint`, `nom`), loaded automatically by direnv (`direnv allow` once), or with `nix develop`.

| Task | Command | Changes the code |
|---|---|---|
| Deploy | `bin/build [host]` | no |
| Update dependencies | `bin/update` (also done nightly by CI) | yes |
| Check | `nix flake check`, then evaluate the hosts (see CI) | no |
| Install a host | `bin/install-host <host>` from the NixOS live ISO | no |

- **`bin/build [host]`** pulls `origin/master` (fast-forward only, on `master`), then runs `nixos-rebuild switch` for one host: this one by default, or another one, built on itself and switched over SSH once reachable (`--build-host`, `--target-host`, sudo's password asked once). It never writes `flake.lock` (`--no-update-lock-file`).
- **`bin/update`** runs `nix flake update`, `bin/update-pkgs` (latest release and hashes of each package in `pkgs/`, plus `vendorHash` and `cargoHash` for those built from source; gnupg-freepg follows FreePG's tags, with their patch list), and prints a Markdown summary. Locally on `master`, it pulls `origin/master` first.
- **`nix flake check`** builds `pkgs/` for the current system. It doesn't fully evaluate the NixOS configurations, so CI also evaluates each host's `config.system.build.toplevel.drvPath`:

  ```sh
  for host in hosts/*/; do
    nix eval --raw ".#nixosConfigurations.$(basename "$host").config.system.build.toplevel.drvPath"; echo
  done
  ```

## Automation (GitHub Actions)

| Workflow | When | What |
|---|---|---|
| `ci.yaml` | Push to `master`, pull requests | yamllint and shellcheck (devShell tools), `nix flake check` on x86_64 and aarch64, host evaluation: `master`'s required checks (ruleset "Protect master"). Merges Dependabot pull requests once everything passed. |
| `update.yaml` | Nightly (02:00 UTC), manually | `bin/update`, then opens a signed pull request as the `sebastka-dependabot-merge` GitHub App, with auto-merge: merged once CI passed. |
| `cache.yaml` | Push to `master` (the update's merge included), manually (never pull requests) | Builds each host and pushes it to our binary cache (`modules/nixos/common/nix-cache.nix`): x86_64 hosts on our runners (`talmox-nix`, ARC in sebastka/homelab), boreas on GitHub's arm runner (`ubuntu-26.04-arm`). |
| Dependabot | Weekly | Updates the actions (pinned by commit), only releases at least 7 days old. |

Servers deploy what is merged on `master` by themselves (`system.autoUpgrade`, rebooting between 04:00 and 06:00 when the kernel changed). Desktops are deployed with `bin/build`.

### Nightly schedule

The hosts' times are local (Europe/Oslo), GitHub's are UTC (02:00 UTC is 03:00 in winter, 04:00 in summer).

| When | Host | What |
|---|---|---|
| 01:00-01:30 | `file` | Kopia snapshots, one per share (`hosts/file/backup.nix`): a few seconds to minutes each |
| 02:00-04:00 | `file` | Kopia full maintenance: renews the object locks, 1-2 h depending on Hetzner |
| 02:00 UTC | GitHub | `update.yaml`, its pull request's CI, then `cache.yaml` once merged |
| 04:00 | `helios` | Upgrade (first: it's the DNS) |
| 04:30-05:00 | Other servers | Upgrade |
| 04:00-06:00 | Servers | Reboot window, when the kernel or initrd changed |

Keep the backups out of the reboot window: a reboot interrupts them, and an interrupted run waits for the next night (`Persistent` only catches up on runs missed while the host was down).

## Installing a host

Example: `geras` (disk layout in `hosts/geras/disko.nix`; its age key, SSH host key and Secure Boot keys pre-generated in `secrets/`).

1. **Firmware:** in the Secure Boot settings (Dell: Expert Key Management, Custom Mode), delete only the **PK** to enter Setup Mode. Keep `dbx`, and keep Secure Boot enabled.
2. **Yubikey:** set a FIDO2 PIN if needed (`ykman fido access change-pin`), it unlocks the disk.
3. **Live ISO:** boot the NixOS ISO, then:

   ```sh
   git clone https://github.com/sebastka/nixos.git && cd nixos
   lsblk                     # check the disk in hosts/<host>/disko.nix
   bin/install-host geras
   ```

   The script sets up GnuPG and pcscd for the Yubikey, decrypts the host's install secrets (before touching the disk), wipes and partitions the disk with disko, enrolls the Yubikey (FIDO2) for LUKS, restores the age key and Secure Boot keys, and runs `nixos-install`.

   **Without the Yubikey on the host** (zeus: no USB-C): on the live ISO, `passwd` (for SSH) and `ip a`; then from another machine with the Yubikey, in this repo: `bin/install-host <host> nixos@<IP>`. It decrypts the secrets there, copies them into the live ISO's RAM, clones the repo on it and runs the install in the same terminal. No FIDO2 enrollment then (TPM hosts don't need one; otherwise the command is printed, for after the first boot).
4. **First boot:** unlock the disk with the Yubikey (PIN and touch; the LUKS passphrase is the fallback). Lanzaboote stages the Secure Boot keys and reboots, then systemd-boot enrolls them (with Microsoft's keys, needed by the NVIDIA option ROM). Check with `bootctl status` (`Secure Boot: enabled (user)`) or `sudo sbctl status`.
5. **User session:** run `gpg --card-status` once per Yubikey (links the GnuPG subkeys to the cards, SSH included).

### `boreas` (Apple Silicon, dual boot with macOS)

NixOS replaces Fedora Asahi Remix in the same space; macOS, its stub volume (the boot picker's "Fedora" entry) and the ESP made by the Asahi installer stay. The steps are at the top of `hosts/boreas/default.nix`; what differs from the steps above:

- **Firmware:** the Wi-Fi, Bluetooth... firmware is extracted by the Asahi installer into the ESP (`vendorfw/firmware.cpio`) and pinned by its hash in `hosts/boreas/default.nix`. Rebuilding it (the Asahi installer from macOS, `curl https://alx.sh | sh`) changes its hash: update it there. The installer can also upgrade m1n1's first stage.
- **Installer:** nixos-apple-silicon's release image (kernel 7.1) crashed in its display driver with the device tree Fedora's m1n1 passes. Build one from our inputs instead, natively on the Mac (Nix on Fedora), with the overlay boreas uses for `avd-fw`: `inputs.nixos-apple-silicon.lib.mkInstallerBootstrapCustom { system = "aarch64-linux"; extraModules = [ { nixpkgs.overlays = [ (final: prev: { inherit (pkgs-unstable) avd-fw; }) ]; } ]; }`. Boot it from the boot picker's "Fedora" entry; in U-Boot, `bootflow scan -l usb`, `bootflow select 0`, `bootflow boot`.
- **USB at boot:** a device already plugged in when Linux starts isn't seen (no Type-C event): when the installer waits for its disk, unplug the stick and plug it in again. The same goes for the Yubikey.
- **Partitions:** Fedora's `/boot` and root are deleted with `sgdisk`, and one partition named `nixos` takes their space (`hosts/boreas/disko.nix` finds it by that name). Never touch Apple's partitions.
- **Live store:** the installer's writable store (RAM) is too small for our flake. Before `bin/install-host`: `sudo mount -o remount,size=12G,nr_inodes=0 /nix/.rw-store`.
- **First boot:** U-Boot keeps Fedora's EFI boot entry, which starts Fedora's GRUB: from U-Boot, `load nvme 0:4 ${kernel_addr_r} EFI/systemd/systemd-bootaa64.efi` then `bootefi ${kernel_addr_r}`, and once NixOS is up, `sudo rm -r /boot/EFI/fedora`.

### `zeus` (dual boot with Windows)

NixOS takes the Samsung 970 EVO Plus 500 GB (Linux Mint before, wiped with its exFAT partition), with its own ESP. The Windows disks (980 PRO 500 GB with Windows' ESP, 980 PRO 2 TB) are never touched. Differences from the steps above:

- **Before, in Windows:** save the BitLocker recovery keys of both drives (`manage-bde -protectors -get C:`), then suspend BitLocker on `C:` (`Suspend-BitLocker -MountPoint C: -RebootCount 0`, as administrator). Enrolling our Secure Boot keys changes what the TPM measures, so Windows would otherwise ask for the recovery key.
- **Firmware (Gigabyte):** CSM disabled. Secure Boot mode Custom, then in key management delete only the **PK** (Setup Mode). Keep `dbx`.
- **Live ISO:** `lsblk` must show the 970 EVO Plus (serial `S4EVNS0N905239P`, `hosts/zeus/disko.nix`) as the disk with Mint's partitions: it's the only disk disko wipes.
- **Disk unlock:** the TPM, enrolled after the first boot and bound to Secure Boot's state (PCR 7, steps in `hosts/zeus/default.nix`), so wake-on-LAN boots all the way; the passphrase when the TPM refuses. No Yubikey: `bin/install-host` enrolls none on TPM hosts.
- **Windows:** NixOS is the default boot entry. Windows is picked in the firmware boot menu (F12), or from NixOS with `sudo efibootmgr --bootnext <number of "Windows Boot Manager">` and a reboot. Our Secure Boot keys include Microsoft's, so Windows still boots. Once it did, resume BitLocker (`Resume-BitLocker -MountPoint C:`).
- **Cleanup:** Mint left `\EFI\ubuntu` on Windows' ESP and an "Ubuntu" boot entry: `sudo efibootmgr -b <number> -B`.

## Secrets (sops-nix)

| File | Content | Encrypted for |
|---|---|---|
| `secrets/common.sops.yaml` | Password hashes of root and sebastian (`root-password`, `sebastian-password`) | GnuPG key, every host |
| `secrets/desktop.sops.yaml` | NetworkManager Wi-Fi PSKs (`nm-wifi-env`), Claude Code's instructions (`claude-md`), Syncthing's folder encryption password (`syncthing-encryption-password`), mcp-nixos's API key (`mcp-nixos-key`) | GnuPG key, desktops |
| `secrets/<host>.sops.yaml` | Every host: its SSH host key (`ssh_host_mldsa44_ed25519_key`), its pull token for our binary cache (`attic-pull-token`). Desktops: their Syncthing identity (`syncthing-cert`, `syncthing-key`). helios: the Cloudflare API token (certificates, dynamic DNS), the local zones' DNSSEC keys, CrowdSec's bouncer key, Tailscale's OAuth client, Kea's API password (`hosts/helios`). file: Kopia's repository password and S3 keys (`kopia-env`) | GnuPG key, the host |
| `secrets/ssh-work.sops.yaml` | Work SSH hosts (`ssh-work-config`, linked as `~/.ssh/config.d/work.conf`) and their keys (`ssh-work-known-hosts`, `~/.ssh/known_hosts.d/inboxcom`) | GnuPG key, desktops |
| `secrets/work.sops.yaml` | Work (inboxcom): Kubernetes clusters and default context (`inboxcom-clusters`, `default-context`, for `inboxcom_kubeconfig`) | GnuPG key, desktops |
| `secrets/tern.sops.yaml` | Tern account files and signatures, names included: a `files` list of `path`/`content` (`users/sebastian/tern.nix`) | GnuPG key, desktops |
| `secrets/<host>-age-key.sops.yaml` | The host's post-quantum age key (its identity for sops-nix) | GnuPG key only |
| `secrets/<host>-secure-boot.sops.yaml` | The host's Secure Boot keys (PK, KEK, db): geras, zeus (helios's is unused: legacy BIOS) | GnuPG key only |

Recipients are defined in `.sops.yaml`: the GnuPG key, and the hosts' age keys. Each host decrypts with its own post-quantum age key (ML-KEM-768 + X25519, `/var/lib/sops-nix/key.txt`), installed by `bin/install-host` or, on a running host, `bin/install-age-key <host>`. The age key and Secure Boot files are only used at install time, by `bin/install-host` (and `bin/install-age-key`).

Plaintext copies follow the `secrets/.<name>.sops.yaml` naming (git-ignored), and encrypt to `secrets/<name>.sops.yaml`:

```sh
sops encrypt secrets/.common.sops.yaml > secrets/common.sops.yaml   # Encrypt a plaintext copy
sops edit secrets/common.sops.yaml                                  # Or edit in place (Yubikey)
for f in secrets/*.sops.yaml; do sops updatekeys "$f"; done         # After changing recipients
```

**Adding a host:** generate its post-quantum age key (`age-keygen -pq`) and its SSH host key (ML-DSA-44/Ed25519: `ssh-keygen -t mldsa44-ed25519`). Add the age key's public key (`age-keygen -y`) as its recipient in `.sops.yaml` and run `sops updatekeys`; store the age key in `secrets/<host>-age-key.sops.yaml` (`age_key`), the SSH host key in `secrets/<host>.sops.yaml` (`ssh_host_mldsa44_ed25519_key`), and its public key in `hosts/<host>/ssh/ssh_host_mldsa44_ed25519_key.pub` (trusted by every host: `modules/nixos/common/openssh.nix`).

## Yubikeys

Two Yubikeys: personal (`private`) and work (`inboxcom`).

| Use | Yubikey application | Details |
|---|---|---|
| Disk unlock (LUKS) | FIDO2 | geras and boreas: PIN and touch at boot, passphrase as fallback (`crypttabExtraOpts`). The other hosts don't use it (see Hosts). |
| SSH | OpenPGP (authentication subkey) | Through gpg-agent (`SSH_AUTH_SOCK`), PIN once. Public keys in `users/sebastian/keys/*.id_ed25519_gpg.pub` |
| Commit signing, sops | OpenPGP | Personal key by default, work key in `~/Dev/Work/` (`users/sebastian/work.nix`, desktops) |

SSH, commit signing and sops all use the OpenPGP applet through gpg-agent and scdaemon: one PIN, no applet switching (which would log the card out). GnuPG and `ykman` share the cards through pcscd.

## Per-project environment (`.envrc`)

[direnv](https://direnv.net) loads a project's `.envrc` when entering its directory (run `direnv allow` after creating or changing it). The variables below switch tools from their default account to another one.

### Bitwarden

Two password manager (`bw`) accounts are configured (`users/sebastian/desktop.nix`, work: `users/sebastian/work.nix`), and one Secrets Manager (`bws`) account:

| Account | Server | `bw` | `bws` |
|---|---|---|---|
| `private` | bitwarden.com | default | — |
| `inboxcom` | vault.bitwarden.eu | ✓ | ✓ |

| Variable | Tool | Value | Default |
|---|---|---|---|
| `BITWARDENCLI_APPDATA_DIR` | `bw` | `$XDG_STATE_HOME/bitwarden-cli/<account>` | `private` |
| `BWS_CONFIG_FILE` | `bws` | `$XDG_CONFIG_HOME/bws/config.toml` (its servers, by profile) | that file |
| `BWS_PROFILE` | `bws` | profile in that file | none (`~/Dev/Work`: `inboxcom`) |
| `BWS_ACCESS_TOKEN` | `bws` | machine account access token | none (`~/Dev/Work`: from the keyring): **secret** |
| `BW_SESSION` | `bw` | output of `bw unlock --raw` | none: **secret** |

The accounts are selected by directory: `~/Dev/Private/.envrc` and `~/Dev/Work/.envrc` are generated (`users/sebastian/desktop.nix`, `users/sebastian/work.nix`) and trusted without `direnv allow`, and direnv loads the nearest one above a project before the project's own `.envrc` (`modules/home/programs/direnv`). Under `~/Dev/Work`: `bw` and `bws` use the inboxcom account, doctl the `inboxcom` context (elsewhere: `karlsenfr`). A work project's own `.envrc` only needs its secrets:

```sh
# Secrets (BWS_ACCESS_TOKEN...) never go in .envrc: keep them in an untracked file (in the project's .gitignore)
source_env_if_exists .envrc.local
```

Notes:

- `bw` accounts are declared with `programs.bw` (`modules/home/programs/bw`, for every user): a private data directory each, in `~/.local/state/bitwarden-cli`, with its server set on creation.
- Each `bw` account keeps its own login: run `bw login` once per account (with its `BITWARDENCLI_APPDATA_DIR`), then `export BW_SESSION="$(bw unlock --raw)"` in the shell when needed. A session only unlocks the account it was created for.
- `~/.config/bws/config.toml` is generated for every user (`modules/home/programs/bws`, profiles from `programs.bws.profiles`): the servers, by profile (`inboxcom`: `vault.bitwarden.eu`, `users/sebastian/work.nix`) and their login cache (`~/.local/state/bws`, a private directory). The token comes from the desktop's keyring (KWallet on Plasma, GNOME Keyring on GNOME and Cinnamon), stored once per desktop with `secret-tool store --label='bws (inboxcom)' service bws account inboxcom`, and read by `~/Dev/Work/.envrc`. Outside `~/Dev/Work`, `bws` has no account. A project can use another machine account (`.envrc.local`).
- Work credentials (`BWS_ACCESS_TOKEN`, `MAILCORE_API_KEY`...) are never in this repository, not even encrypted: it is public. They stay in the inboxcom vault, e.g. in `.envrc.local`, with the inboxcom `BITWARDENCLI_APPDATA_DIR` and an unlocked session (`BW_SESSION`): `export BWS_ACCESS_TOKEN="$(bw get password <item>)"`.

## Coding agents

Claude Code and the GitHub Copilot CLI are installed on desktops from nixpkgs-unstable (`modules/home/programs/coding-agents`; Codex too, but disabled: `programs.codex.enable`): they move fast, and are updated with `flake.lock`, never by themselves (Copilot's self-update is off: `COPILOT_AUTO_UPDATE=false`). Their config directories are in `~/.config`, not `~/`:

| Agent | Command | Config directory | VS Code | Zed (ACP) |
|---|---|---|---|---|
| Claude Code | `claude` | `~/.config/claude` (`CLAUDE_CONFIG_DIR`) | our CLI (`claudeCode.claudeProcessWrapper`) | `claude-agent-acp`, running our CLI |
| Codex | `codex` | `~/.config/codex` (`CODEX_HOME`) | our CLI (`chatgpt.cliExecutable`) | `codex-acp`, running our CLI (`CODEX_PATH`) |
| GitHub Copilot | `copilot` | `~/.config/copilot` (`COPILOT_HOME`) | VS Code's built-in Copilot, with its own bundled CLI | our CLI (`copilot --acp`) |

Editors use the same config directories as the terminal: one login per agent. Claude Code's `CLAUDE.md` is a link to the `claude-md` secret (`users/sebastian/desktop.nix`): edit the secret, not the file.

## Desktop keyring

Apps keep their secrets (Tern's, `gh`'s, `bws`'s token, Chromium's key...) in the desktop environment's keyring, through the Secret Service API: KWallet on Plasma, GNOME Keyring on GNOME and Cinnamon. Each stores them in its own file, so they don't follow when a host changes desktop environment. To move them, either way:

```sh
bin/keyring-export   # In the old desktop environment: every item, encrypted to our GnuPG key, in ~/.local/state
# Deploy the new desktop environment, reboot, log in
bin/keyring-import   # In the new one (Yubikey): into its default collection, then deletes the export
```

Chromium uses the Secret Service on every desktop environment (`--password-store=gnome-libsecret`, `modules/nixos/desktop`), so its saved passwords follow too. Its key from before, in KWallet's own format, is also imported where libsecret looks for it.

## Known caveats

- **Hibernation after a kernel update:** reboot before hibernating. Otherwise the next boot starts the new kernel, which refuses the hibernation image of the old one, and the session is lost.
- **NVIDIA dGPU on geras:** powered off by kernel runtime PM (no driver bound, see `hosts/geras/default.nix`). Never combine it with bbswitch: both at boot froze the machine.
- **Impermanence:** a path added to a host's `impermanence.nix` starts empty: copy its current state into `/persist` before the reboot that mounts it.
- **Copilot in VS Code:** its CLI sessions watch `~/.copilot/session-state` (hard-coded), so they may recreate `~/.copilot`, and miss sessions in `COPILOT_HOME`.
- **boreas's Wi-Fi:** its firmware (Broadcom BCM4387, `brcmfmac`) stops answering during sustained transfers on the 5 GHz network ("Timeout on response for query command"), until the driver is reloaded: `sudo modprobe -r brcmfmac_wcc brcmfmac && sudo modprobe brcmfmac`. Neither power saving off nor `brcmfmac.roamoff=1` helped; the 2.4 GHz network held (at ~20 MB/s). Syncthing is limited to ~20 MB/s on boreas meanwhile.
- **Default apps:** `~/.config/mimeapps.list` comes from home-manager, read-only: "Always open with" and apps' "set as default" don't save; set them in the module of the app (`xdg.mimeApps.defaultApplications`).
- **Plasma's pinned launchers:** one pinned from a running window is saved by its path in the Nix store, which garbage collection deletes. They are rewritten as application IDs at each login (`modules/nixos/plasma`); pinning from the application menu avoids it.
