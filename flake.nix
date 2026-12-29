{
  description = "Sebastian's NixOS configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11"; # As nixpkgs' release
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-apple-silicon = {
      url = "github:nix-community/nixos-apple-silicon";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    disko = {
      # master: its image builder (hosts/file) needs a fix for NixOS 26.11's vmTools that no release has yet
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Locked at its latest release candidate by bin/update, not master's head. Its own nixpkgs (no follows): the same
    # derivation as its CI's, whose closure the cache workflow imports instead of building it.
    tern.url = "github:sebastka/tern";
    # Texel's desktop app (modules/nixos/plasma): locked at its `edge` pre-release's commit by bin/update. Its own nixpkgs
    # (no follows), as Tern: the same derivation as its CI's, whose closure the cache workflow imports instead of
    # building it.
    texel.url = "github:sebastka/texel";
    # Rusty Teams (modules/nixos/desktop/rusty-teams.nix, sandboxed with nixpak): locked at its latest stable release by bin/update, not master's head (nor its
    # nightlies). Built from source (no binary cache of its own), on our nixpkgs-unstable: upstream's is nixos-unstable too.
    rusty-teams = {
      url = "github:danieldaeschle/rusty-teams";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    # Bubblewrap sandboxes for Nix packages (modules/nixos/desktop/rusty-teams.nix)
    nixpak = {
      url = "github:nixpak/nixpak";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Locked at its latest release candidate by bin/update, not master's head
    plasma-nm-ts = {
      url = "github:sebastka/plasma-nm-ts";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      nixos-hardware,
      home-manager,
      sops-nix,
      nixos-apple-silicon,
      impermanence,
      disko,
      lanzaboote,
      tern,
      rusty-teams,
      nixpak,
      plasma-nm-ts,
      texel,
    }:
    let
      mkPkgsUnstable =
        system:
        import nixpkgs-unstable {
          inherit system;
          config.allowUnfree = true;
        };
    in
    {
      # Packages from pkgs/, for both systems: used as `nix flake check` checks
      # (CI builds them natively on x86_64 and aarch64). Each only on the systems its meta.platforms
      # lists: evaluating one elsewhere throws (e.g. a package with only an x86_64 release).
      packages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          # pkgs-unstable too, for packages built on unstable's (pkgs/ansible-lint)
          callPackage = pkgs.newScope { pkgs-unstable = mkPkgsUnstable system; };
        in
        nixpkgs.lib.filterAttrs (_: nixpkgs.lib.meta.availableOn pkgs.stdenv.hostPlatform) (
          nixpkgs.lib.mapAttrs (name: _: callPackage ./pkgs/${name} { }) (builtins.readDir ./pkgs)
        )
      );
      checks = self.packages;

      # Tools to work on this repo, loaded by direnv (.envrc) and used by CI (`nix develop -c ...`).
      # GnuPG comes from the host (configured gpg-agent and pinentry).
      devShells = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              sops # Secrets (secrets/*.sops.yaml)
              age # Hosts' age keys: age-keygen -pq (.sops.yaml, bin/install-age-key)
              sbctl # Secure Boot keys (secrets/*-secure-boot.sops.yaml)
              nixfmt
              shellcheck
              yamllint
              nix-output-monitor # nom: build progress in bin/build
            ];
          };
        }
      );

      # Coder's workspaces (homes/coder): standalone Home Manager, x86_64 like the cluster's nodes
      homeConfigurations.coder = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs {
          system = "x86_64-linux";
          config.allowUnfree = true;
        };
        modules = [ ./homes/coder ];
      };

      # Dell XPS 15 7590 (2020)
      nixosConfigurations.geras = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit
            self
            nixos-hardware
            home-manager
            sops-nix
            impermanence
            disko
            lanzaboote
            ;
          pkgs-unstable = mkPkgsUnstable "x86_64-linux";
        };
        modules = [
          ./hosts/geras
          ./users/sebastian
        ];
      };

      # Tower PC: Gigabyte X570 AORUS XTREME, Ryzen 9 5950X, Radeon RX 6800 XT. Dual boot with Windows.
      nixosConfigurations.zeus = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit
            self
            nixos-hardware
            home-manager
            sops-nix
            disko
            impermanence
            lanzaboote
            ;
          pkgs-unstable = mkPkgsUnstable "x86_64-linux";
        };
        modules = [
          ./hosts/zeus
          ./users/sebastian
        ];
      };

      # Protectli FW6: the router
      nixosConfigurations.helios = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit
            self
            home-manager
            sops-nix
            disko
            impermanence
            lanzaboote
            ;
          pkgs-unstable = mkPkgsUnstable "x86_64-linux";
        };
        modules = [
          ./hosts/helios
          ./users/sebastian
        ];
      };

      # KubeVirt VM in the homelab cluster: the NFS server replacing file01
      nixosConfigurations.file = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit
            self
            home-manager
            sops-nix
            disko
            impermanence
            ;
          pkgs-unstable = mkPkgsUnstable "x86_64-linux";
        };
        modules = [
          ./hosts/file
          ./users/sebastian
        ];
      };

      # helios's installer: the live ISO as the router, while helios is installed over SSH (hosts/helios/installer.nix)
      nixosConfigurations.helios-installer = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [ ./hosts/helios/installer.nix ];
      };

      # MacBook Pro j314sap (2021) - NixOS on Asahi
      nixosConfigurations.boreas = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit
            self
            home-manager
            sops-nix
            nixos-apple-silicon
            disko
            impermanence
            ;
          pkgs-unstable = mkPkgsUnstable "aarch64-linux";
        };
        modules = [
          ./hosts/boreas
          ./users/sebastian
        ];
      };
    };
}
