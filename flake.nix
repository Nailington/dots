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

    flameshot.url = "github:flameshot-org/flameshot";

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
      home-manager,
      rofi-themes,
      nix-index,
      nix-flatpak,
      rofi-tools,
      nix-cachyos-kernel,
      flameshot,
      helium,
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
      pkgs = pkgsFor system;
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
          codex = pkgs.codex;
          google-sans = pkgs.google-sans;
          google-sans-flex = pkgs.google-sans-flex;
          kolf = pkgs.kolf;
          t3code = pkgs.t3code;
          twitch-drops-miner = pkgs.twitch-drops-miner;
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
          inherit (pkgs) althea singularcard auto-rob kde-craft sweetpad sweetpad-vscode sim-relay t3code-wow calcite calcite-nightly calcite-latest calcite-fork;
        } // pkgs.lib.optionalAttrs (system == "aarch64-linux") {
          inherit (pkgs) calcite calcite-nightly calcite-latest calcite-fork;
        });

      overlays.default = final: prev:
      let
        system = final.stdenv.hostPlatform.system;
        # Override before buildDotnetModule resolves the NuGet dependency files.
        discordChatExporterFork = package: nugetDeps: package.override {
          buildDotnetModule = args: final.buildDotnetModule (finalAttrs:
            let old = args finalAttrs;
            in old // {
              version = "2.48.1";
              src = final.fetchFromGitHub {
                owner = "Nailington";
                repo = "DiscordChatExporter";
                tag = finalAttrs.version;
                hash = "sha256-PRPlTy7FjgzA55ns52DGfvE/F1MY9fU7n/muQQfMyqo=";
              };
              inherit nugetDeps;
              meta = old.meta // {
                homepage = "https://github.com/Nailington/DiscordChatExporter";
                changelog = "https://github.com/Nailington/DiscordChatExporter/releases/tag/${finalAttrs.version}";
              };
            });
        };
      in {
        # Use upstream binaries at the locked versions: unstable-small can miss
        # cached source builds, making Electron/Chromium take hours to compile.
        electron_43 = prev.electron_43-bin;
        electron_44 = prev.electron_44-bin;
        electron_45 = prev.electron_45-bin;

        codex = final.callPackage ./pkgs/codex { };

        # T3 >= 0.1.10 uses `agy acp`; the standalone ACP ZIP has separate versions.
        # Keep the legacy entry points on the same runtime as the installed CLI.
        antigravity-acp = final.runCommand "antigravity-acp-${final.antigravity-cli.version}" {
          pname = "antigravity-acp";
          inherit (final.antigravity-cli) version;
          nativeBuildInputs = [ final.makeBinaryWrapper ];
          meta = prev.antigravity-acp.meta // {
            description = "ACP stdio server from the Antigravity CLI";
          };
        } ''
          mkdir -p "$out/bin"
          makeBinaryWrapper ${final.lib.getExe final.antigravity-cli} "$out/bin/agy_acp_server" \
            --add-flags acp
          ln -s agy_acp_server "$out/bin/agy_acp_server.par"
        '';

        rofi-themes-collection = final.callPackage ./pkgs/rofi-themes {
          rofiThemesSrc = rofi-themes;
        };
        posys-cursor-scalable = final.callPackage ./pkgs/posys-cursor-scalable { };
        # fix-nwse-resize-symlink-name: use the standard nwse-resize cursor name.
        posy-cursors = prev.posy-cursors.overrideAttrs (old: {
          version = "1.6-unstable-2025-05-08";
          src = final.fetchFromGitHub {
            owner = "nsn90255";
            repo = "posy-improved-cursor-linux";
            rev = "577988ace2ebff466a44324abe9a01970b183716";
            hash = "sha256-xce/y79oNvg7FAcoSIgDKiEAiXFncz6boA1n/WOaUjs=";
          };
          meta = old.meta // {
            homepage = "https://github.com/nsn90255/posy-improved-cursor-linux/tree/fix-nwse-resize-symlink-name";
          };
        });
        seguiemj = final.callPackage ./pkgs/seguiemj { };
        hojas-de-plata = final.callPackage ./pkgs/hojas-de-plata { };
        google-sans = final.callPackage ./pkgs/google-sans { };
        google-sans-flex = final.callPackage ./pkgs/google-sans-flex { };
        althea = final.callPackage ./pkgs/althea { };
        singularcard = final.callPackage ./pkgs/singularcard { };
        cider = final.callPackage ./pkgs/cider { };
        twitch-drops-miner = final.callPackage ./pkgs/twitch-drops-miner { };
        auto-rob = final.callPackage ./pkgs/auto-rob { };
        # x86_64-linux only; evaluating it elsewhere fails only when forced.
        calcite-nightly = final.callPackage ./pkgs/calcite { src = inputs.calcite-src; };
        calcite-latest = final.callPackage ./pkgs/calcite { src = inputs.calcite-latest-src; };
        # Compatibility name for existing configurations and scripts.
        calcite = final.calcite-nightly;
        calcite-fork = final.calcite-nightly.override { src = inputs.calcite-fork-src; };
        kde-craft = final.callPackage ./pkgs/kde-craft { };
        sweetpad = final.callPackage ./pkgs/sweetpad { };
        sweetpad-vscode = final.callPackage ./pkgs/sweetpad-vscode { };
        t3code-wow = final.stdenvNoCC.mkDerivation (finalAttrs: {
          pname = "t3code-wow";
          version = "0.6.0";
          src = final.fetchFromGitHub {
            owner = "ryanrhughes";
            repo = "t3code-wow";
            tag = "v${finalAttrs.version}";
            hash = "sha256-MtExSu4y/RQh4Pdk4Rol1LFd2wVS+1vvntBhXXjcn1g=";
          };
          postPatch = ''
            # Keep the installed copy writable for subsequent upstream installs.
            substituteInPlace install.sh \
              --replace-fail 'cp -r "$src/bridge"' 'cp -r --no-preserve=mode "$src/bridge"' \
              --replace-fail 'cp -r "$src/addon"' 'cp -r --no-preserve=mode "$src/addon"'
          '';
          dontBuild = true;
          installPhase = ''
            runHook preInstall
            mkdir -p "$out/share/t3code-wow"
            cp -r install.sh bridge addon "$out/share/t3code-wow/"
            runHook postInstall
          '';
          meta.homepage = "https://github.com/ryanrhughes/t3code-wow";
        });
        # Its flake creates a separate package set, so pass our binary runtime.
        sim-relay = inputs.sim-relay.packages.${system}.default.override {
          electron = final.electron;
        };
        kolf = inputs.kolf.packages.${system}.default;

        discordchatexporter-cli = (discordChatExporterFork prev.discordchatexporter-cli
          ./pkgs/discordchatexporter/cli-deps.json).overrideAttrs (_: {
          # SQLite and HttpCloak add native libraries; only wrap the CLI itself.
          dotnetExecutables = [ "DiscordChatExporter.Cli" ];
        });
        discordchatexporter-desktop = (discordChatExporterFork prev.discordchatexporter-desktop
          ./pkgs/discordchatexporter/desktop-deps.json).overrideAttrs (_: {
          # Keep the existing Nix package's XDG config path for saved settings.
          postPatch = ''
            substituteInPlace DiscordChatExporter.Gui/StartOptions.cs \
              --replace-fail 'Environment.SpecialFolder.LocalApplicationData' 'Environment.SpecialFolder.ApplicationData' \
              --replace-fail 'SettingsDirectoryName = "DiscordChatExporter"' 'SettingsDirectoryName = "discordchatexporter"'
          '';
        });

        # Pin the published nightly and its dependencies together.
        t3code = let
          # This nightly's lockfile records undici as a direct version.
          repairUndici = version: final.lib.optionalString (version == "0.1.17-nightly.20261212.6133") ''
            substituteInPlace apps/server/package.json \
              --replace-fail '"undici": "catalog:"' '"undici": "8.12.4"'
          '';
          unwrapped = prev.t3code.unwrapped.overrideAttrs (finalAttrs: old: {
            version = "0.1.17-nightly.20261212.6133";
            src = final.fetchFromGitHub {
              owner = "pingdotgg";
              repo = "t3code";
              rev = "v0.1.17-nightly.20261212.6133";
              hash = "sha256-QiiTp67uvzcJOWe3qjQsC2WeLFEzg7vIjpM7TD2IaRk=";
            };
            pnpmDeps = old.pnpmDeps.override (args: {
              inherit (finalAttrs) src version;
              postPatch = (args.postPatch or "") + repairUndici finalAttrs.version;
              hash = "sha256-BOXiyB77KQ1Yp7/v5T50ptvXt66pxukpJD49RAS7X/k=";
            });
            # The nightly already defaults to 127.0.0.1 in Vite.
            postPatch = builtins.replaceStrings [ ''
              substituteInPlace apps/web/vite.config.ts \
                --replace-fail 'const host = explicitHost || "localhost";' \
                               'const host = explicitHost || "127.0.0.1";'

            '' ] [ "" ] (old.postPatch or "") + repairUndici finalAttrs.version;
            meta = old.meta // {
              changelog = "https://github.com/pingdotgg/t3code/releases/tag/v${finalAttrs.version}";
            };
          });
          resourceMonitor = (prev.t3code.resourceMonitor.override {
            t3code-unwrapped = unwrapped;
          }).overrideAttrs (_: {
            cargoHash = "sha256-QartZALjE2BxgfKcV3CJjtG6oSNE/Vcbz2ESx1UrRbk=";
          });
        in (prev.t3code.override {
          t3code-unwrapped = unwrapped;
          t3code-resource-monitor = resourceMonitor;
        }).overrideAttrs (old: {
          nativeBuildInputs = (old.nativeBuildInputs or []) ++ [ final.makeWrapper ];
          # node-pty's Linux prebuild lacks a C++ runtime search path.
          # Drop the LD_LIBRARY_PATH additions once nixpkgs#569702 reaches the input.
          # symlinkJoin embeds postBuild in buildCommand before overrideAttrs.
          buildCommand = old.buildCommand + ''
            wrapProgramBinary "$out/bin/t3" \
              --prefix LD_LIBRARY_PATH : ${final.lib.makeLibraryPath [ final.stdenv.cc.cc.lib ]}
            # The service owns ~/.t3 and port 3773 even when Desktop starts first.
            # Expand HOME at launch time and ignore any inherited service settings.
            wrapProgramShell "$out/bin/t3code-desktop" \
              --prefix LD_LIBRARY_PATH : ${final.lib.makeLibraryPath [ final.stdenv.cc.cc.lib ]} \
              --set T3CODE_PORT 3774 \
              --run 'export T3CODE_HOME="$HOME/.t3-desktop"'
          '';
        });

        # VMware ships GTK 3.14, which cannot render DMS's modern adw-gtk3
        # theme. Keep VMware's C++ interfaces (old gtkmm ABI), but load the
        # system C GTK stack and font libraries through its system-lib mode.
        vmware-workstation = let
          # Newer patchelf versions move vmnet-natd's .dynamic into a read-only
          # LOAD segment, crashing ld.so when it writes DT_DEBUG at startup.
          vmwarePatchelf = prev.patchelf.overrideAttrs (_: {
            version = "0.15.2";
            src = prev.fetchurl {
              url = "https://github.com/NixOS/patchelf/releases/download/0.15.2/patchelf-0.15.2.tar.bz2";
              hash = "sha256-F3RfVkFZyOIo/EEtplogSLhGxLa0Igt3y/IkFuAvLXw=";
            };
          });
          workstation = prev.vmware-workstation.overrideAttrs (old: {
            nativeBuildInputs = [ vmwarePatchelf ] ++ (old.nativeBuildInputs or []);
            # nixpkgs omits the bundled Windows Tools image; the install menu
            # looks for it under the package's own libdir/isoimages.
            postInstall = (old.postInstall or "") + ''
              install -m644 unpacked/vmware-tools-windows/windows.iso \
                "$out/lib/vmware/isoimages/windows.iso"
            '';
          });
        in final.symlinkJoin {
          name = "vmware-workstation-${workstation.version}";
          inherit (workstation) version meta;
          paths = [ workstation ];
          nativeBuildInputs = [ final.makeWrapper ];
          postBuild = ''
            # System GTK also needs its schemas and image loaders; VMware's
            # bundled GTK data does not match the libraries loaded above.
            for program in vmware vmplayer; do
              wrapProgram "$out/bin/$program" \
                --set VMWARE_USE_SYSTEM_LIBS 1 \
                --set GDK_BACKEND x11 \
                --set GSETTINGS_SCHEMA_DIR ${final.gtk3}/share/gsettings-schemas/${final.gtk3.name}/glib-2.0/schemas \
                --set GDK_PIXBUF_MODULE_FILE ${final.librsvg}/${final.gdk-pixbuf.binaryDir}/loaders.cache \
                --set-default XDG_DATA_DIRS /usr/local/share:/usr/share \
                --prefix XDG_DATA_DIRS : ${final.lib.makeSearchPath "share" (with final; [ shared-mime-info hicolor-icon-theme adwaita-icon-theme ])}:${final.gsettings-desktop-schemas}/share/gsettings-schemas/${final.gsettings-desktop-schemas.name} \
                --prefix LD_LIBRARY_PATH : ${final.lib.makeLibraryPath (with final; [
                  stdenv.cc.cc.lib gtk3 glib cairo pango fontconfig gdk-pixbuf
                  at-spi2-core expat freetype harfbuzz fribidi pixman libpng
                ])}
            done
            # Upstream desktop entries use absolute paths, bypassing PATH.
            for desktop in vmware-workstation.desktop vmware-player.desktop; do
              cp --remove-destination \
                ${workstation}/share/applications/$desktop \
                "$out/share/applications/$desktop"
              chmod u+w "$out/share/applications/$desktop"
              substituteInPlace "$out/share/applications/$desktop" \
                --replace-fail '${workstation}/bin/' "$out/bin/"
            done
          '';
        };

        # The upstream flake's Rust build needs pkg-config and libzstd for zstd-sys.
        nix-index = if system == "aarch64-linux" then prev.nix-index
          else nix-index.packages.${system}.default.overrideAttrs (old: {
            nativeBuildInputs = final.lib.unique ((old.nativeBuildInputs or []) ++ [ final.pkg-config ]);
            buildInputs = final.lib.unique ((old.buildInputs or []) ++ [ final.zstd ]);
          });

        # Interim until nixpkgs PR merges — github:Nytelife26/nixpkgs/helium/init
        helium = helium.legacyPackages.${system}.helium;

        # libguestfs is marked broken because guestmount still needs FUSE 2.
        # OSX-KVM uses guestfish, so build without the optional FUSE support.
        # https://libguestfs.org/guestfs-building.1.html
        libguestfs = prev.libguestfs.overrideAttrs (old: {
          buildInputs = final.lib.remove prev.fuse old.buildInputs;
          configureFlags = old.configureFlags ++ [ "--disable-fuse" ];
          meta = old.meta // { broken = false; };
        });

        # sphinxHook reads only the first array item with structured attrs,
        # skipping khal's man output. Remove once the hook handles arrays.
        khal = prev.khal.overrideAttrs (_: {
          sphinxBuilders = "html man";
        });

        # nixpkgs#426717 — koffydrop: doCheck off only for i686, keeps x86_64 openldap cached
        openldap = prev.openldap.overrideAttrs (_: {
          doCheck = !prev.stdenv.hostPlatform.isi686;
        });

        # azahar 2125.1.3: glibc 2.42 no longer transitively provides cstring
        # https://github.com/azahar-emu/azahar/pull/2232
        azahar = prev.azahar.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            sed -i '1i#include <cstring>' src/audio_core/cubeb_sink.cpp src/audio_core/cubeb_input.cpp
          '';
        });

        # aseprite 1.3.18 + fmt 12: fmt::format moved out of fmt/core.h
        # (quoted include in strings.h; nixpkgs added this in a later bump)
        aseprite = prev.aseprite.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            if grep -q '"fmt/core.h"' src/app/i18n/strings.h; then
              substituteInPlace src/app/i18n/strings.h \
                --replace-fail '"fmt/core.h"' '"fmt/format.h"'
            fi
          '';
        });
      };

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
          nixos-raspberrypi = inputs.nixos-raspberrypi;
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
      devShells.${system}.craft = pkgs.kde-craft.devShell;
    };
}
