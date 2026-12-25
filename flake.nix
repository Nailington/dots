{
  description = "Potter's NixOS Configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable-small";

    # Custard's OS and apps use full unstable, independently of x86_64.
    nixpkgs-aarch64.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Keep its own nixpkgs pin: the Pi kernel/firmware must match its Cachix builds.
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/develop";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Intel Mac (x86_64-darwin) is unsupported on nixos-unstable/26.11.
    # Keep Linux on nixos-unstable-small; Darwin follows 26.05 until it EOL's end of 2026.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nixpkgs-darwin.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";

    darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      # inputs.nixpkgs.follows = "nixpkgs-darwin";
    };

    home-manager-darwin = {
      url = "github:nix-community/home-manager/release-26.05";
      # inputs.nixpkgs.follows = "nixpkgs-darwin";
    };

    # Darwin-only. Do not import determinate.nixosModules on Linux hosts.
    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/3";

    nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };

    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };

    # Nailington's rofi themes (fork of adi1090x/rofi)
    rofi-themes = {
      url = "github:Nailington/rofi";
      flake = false;
    };

    nix-index = {
      url = "github:nix-community/nix-index";
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";

    rofi-tools.url = "github:szaffarano/rofi-tools";

    # CachyOS-patched kernel (do not override nixpkgs on this input)
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel";

    # Use the signed CachyOS artifacts packaged by Nyx without its global overlay.
    nyx-eac = {
      url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
      flake = false;
    };

    # renatus777rr/OSX-KVM-updated — scripts + OpenCore + OVMF (devShell flake ignored via flake = false)
    osx-kvm = {
      # GitHub archives do not support submodules; keep the existing locked source.
      url = "github:renatus777rr/OSX-KVM-updated";
      flake = false;
    };

    helium = {
      url = "github:Nytelife26/nixpkgs/helium/init";
    };

    rockpload = {
      url = "github:LEX0RE/rockpload";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-anywhere = {
      url = "github:nix-community/nixos-anywhere";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Don't follow nixpkgs — Spicetify must track a Spotify version it can patch.
    # https://gerg-l.github.io/spicetify-nix/usage.html
    spicetify-nix.url = "github:Gerg-L/spicetify-nix";

    # Keep the upstream nixpkgs pins to match the Dux Labs binary cache.
    dms.url = "github:AvengeMedia/DankMaterialShell";
    dank-greeter.url = "github:AvengeMedia/dank-greeter";

    # Needed for DMS niri.includes (rewrites config.kdl). Package still comes from nixpkgs.
    niri = {
      url = "github:sodiboo/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    qtengine = {
      url = "github:kossLAN/qtengine";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Unofficial ChatGPT Community desktop (codex-desktop). Follow nixpkgs so
    # the wrapper's runtime libraries match this system's nix-ld.
    # https://github.com/ilysenko/codex-desktop-linux/blob/main/docs/nix.md
    codex-desktop-linux = {
      url = "github:ilysenko/codex-desktop-linux";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sim-relay = {
      url = "github:Nailington/sim-relay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    app-store-connect-cli = {
      url = "github:rorkai/App-Store-Connect-CLI";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # Official Linux helper release for WoW Forever.
    ahprice = {
      url = "tarball+https://ahprice.com/download/AHPrice-linux.tar.gz";
      flake = false;
    };

    # Online multiplayer fork; retain upstream's tested nixpkgs pin.
    kolf.url = "github:Cattn/kolf/multi-proto";

    # Calcite (Minecraft server in Calx) sources. See docs/calcite-package.md.
    # Re-point without editing: nix build .#calcite-latest --override-input calcite-latest-src 'github:Nailington/calcite/<branch-or-sha>'
    calcite-src = {
      url = "github:ellipog/calcite";
      flake = false;
    };
    calcite-latest-src = {
      url = "github:ellipog/calcite";
      flake = false;
    };
    calcite-fork-src = {
      url = "github:Nailington/calcite/2df5e86c974c4ceaf7307191bea5cb890fa688dc"; # branch local/ports-rebased-2
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nix-flatpak,
      nix-cachyos-kernel,
      rockpload,
      disko,
      ...
    }@inputs:
    let
      system = "x86_64-linux";

      inherit (import ./lib/hosts.nix { inherit self inputs; })
        mkNixosHost
        mkHomeConfiguration
        mkDarwinHost
        ;

      linuxSystems = [ "x86_64-linux" "aarch64-linux" ];
      pkgsFor = platform: import
        (if platform == "aarch64-linux" then inputs.nixpkgs-aarch64 else nixpkgs) {
        system = platform;
        config = {
          allowUnfree = true;
        };
        overlays = [ self.overlays.default ];
      };
    in
    {
      packages = nixpkgs.lib.genAttrs linuxSystems (system:
        let
          pkgs = pkgsFor system;
          inherit
            (import ./pkgs/nh-wrapped.nix {
              inherit pkgs;
              syncAgeRecipientsText = builtins.readFile ./scripts/sync-age-recipients.sh;
            })
            sync-age-recipients
            nh
            ;
          nixos-anywhere-unwrapped =
            inputs.nixos-anywhere.packages.${system}.nixos-anywhere
              or inputs.nixos-anywhere.packages.${system}.default;
        in
        {
          inherit sync-age-recipients nh;
          update-local-packages = (pkgs.writeShellApplication {
            name = "update-local-packages";
            runtimeInputs = [
              # nix-update captures hash-fetching stderr to parse the result.
              # Tee it to the terminal while retaining that captured output.
              # Materialize lazy flake sources before nix-update evaluates them.
              (pkgs.nix-update.overrideAttrs (old: {
                patches = (old.patches or [ ]) ++ [ ./pkgs/nix-update-stream-logs.patch ];
              }))
            ] ++ (with pkgs; [ nix git coreutils diffutils gh jq ]);
            text = builtins.readFile ./scripts/update-local-packages.sh;
          }).overrideAttrs (old: {
            nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.installShellFiles ];
            buildCommand = old.buildCommand + ''
              cat > _update-local-packages <<'EOF'
              #compdef update-local-packages

              local state package description
              local -a packages options selected
              local have_package=false
              selected=("''${(@)words[2,CURRENT-1]}")

              # --list is read-only and keeps completion in sync with the updater.
              while read -r package description; do
                if (( ''${selected[(Ie)$package]} )); then
                  have_package=true
                else
                  packages+=("$package:$description")
                fi
              done < <(update-local-packages --list)

              options=(
                '(-h --help --list *)'{-h,--help}'[Show help]'
                '(-h --help --list *)--list[Show supported packages and update policies]'
                '--build[Build each updated package]'
                '--skip-custard[Skip ARM downloads for multi-arch packages]'
                '--flake[Local flake checkout]:directory:_directories'
              )
              if ! $have_package; then
                options+=('(*)--all[Update all supported packages]')
              fi

              _arguments -C "$options[@]" '(--all)*:package:->packages' && return
              if [[ $state == packages ]]; then
                _describe 'package' packages
              fi
              EOF
              installShellCompletion --zsh _update-local-packages
            '';
          });
          inherit (pkgs) codex google-sans google-sans-flex kolf t3code twitch-drops-miner calcite calcite-nightly calcite-latest calcite-fork;
          nixos-remote-install = pkgs.writeShellApplication {
            name = "nixos-remote-install";
            runtimeInputs = (with pkgs; [
              age
              openssh
              curl
              jq
              git
              nix
              coreutils
              findutils
            ]) ++ [
              sync-age-recipients
              nixos-anywhere-unwrapped
            ];
            text = ''
              export NIXOS_ANYWHERE_REAL="${nixos-anywhere-unwrapped}/bin/nixos-anywhere"
              ${builtins.readFile ./scripts/nixos-remote-install.sh}
            '';
          };
          nixos-sd-image = pkgs.writeShellApplication {
            name = "nixos-sd-image";
            runtimeInputs = (with pkgs; [
              nix git coreutils python3 util-linux e2fsprogs mtools zstd
            ]) ++ [ self.packages.${system}.nixos-remote-install ];
            text = builtins.readFile ./scripts/nixos-sd-image.sh;
          };
        } // pkgs.lib.optionalAttrs (system == "x86_64-linux") {
          inherit (pkgs) althea singularcard auto-rob kde-craft sweetpad sweetpad-vscode sim-relay t3code-wow;
        });

      overlays.default = import ./overlays { inherit inputs; };

      nixosConfigurations.roundabout = mkNixosHost {
        inherit system;
        modules = [
          ./hosts/roundabout
          nix-flatpak.nixosModules.nix-flatpak
          rockpload.nixosModules.default
        ];
        homeModules = [
          ./home/potter
          ./hosts/roundabout/home.nix
        ];
        extraOverlays = [
          nix-cachyos-kernel.overlays.pinned
        ];
      };

      # Headless server — nixos-remote-install --flake .#abacab (see hosts/abacab/disk.nix).
      nixosConfigurations.abacab = mkNixosHost {
        inherit system;
        modules = [
          ./hosts/abacab
          disko.nixosModules.disko
        ];
        homeModules = [
          ./home/potter
          ./hosts/abacab/home.nix
        ];
      };

      # Raspberry Pi 5 — microSD boot, niri + DMS, native aarch64 packages.
      nixosConfigurations.custard = mkNixosHost {
        system = "aarch64-linux";
        specialArgs = {
          inherit self inputs;
          inherit (inputs) nixos-raspberrypi;
        };
        modules = [
          ./hosts/custard
          inputs.nixos-raspberrypi.nixosModules.raspberry-pi-5.base
          inputs.nixos-raspberrypi.nixosModules.raspberry-pi-5.display-vc4
          inputs.nixos-raspberrypi.nixosModules.raspberry-pi-5.bluetooth
          inputs.nixos-raspberrypi.nixosModules.sd-image
          disko.nixosModules.disko
        ];
        homeModules = [
          ./home/potter
          ./hosts/custard/home.nix
        ];
      };

      # 2017 Intel iMac (OCLP). nix-darwin-26.05 + nixpkgs-26.05-darwin (Intel dropped
      # in 26.11). Homebrew via nix-homebrew. Home: zsh/OMZ only — not Linux modules.
      darwinConfigurations.ewbtciast = mkDarwinHost {
        system = "x86_64-darwin";
        modules = [ ./hosts/ewbtciast ];
        homeModules = [ ./hosts/ewbtciast/home.nix ];
      };

      # Scaffold for non-NixOS / HM-only machines. roundabout itself still uses
      # HM-as-NixOS-module via mkNixosHost above; this output is the pattern for
      # future Ubuntu/Fedora+Nix boxes (same home modules, no NixOS profiles).
      homeConfigurations."potter@roundabout" = mkHomeConfiguration {
        inherit system;
        modules = [
          # Standalone HM does not inherit this from niri's NixOS module.
          inputs.niri.homeModules.niri
          ./home/potter
          ./hosts/roundabout/home.nix
        ];
      };

      # FHS sandbox + wrappers. Craft itself lives in ~/CraftRoot (writable).
      devShells.${system}.craft = (pkgsFor system).kde-craft.devShell;
    };
}
