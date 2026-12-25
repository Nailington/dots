# Linux-only package overlay, exposed as overlays.default by flake.nix.
{ inputs }:
final: prev:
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

  codex = final.callPackage ../pkgs/codex { };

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

  rofi-themes-collection = final.callPackage ../pkgs/rofi-themes {
    rofiThemesSrc = inputs.rofi-themes;
  };
  posys-cursor-scalable = final.callPackage ../pkgs/posys-cursor-scalable { };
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
  seguiemj = final.callPackage ../pkgs/seguiemj { };
  hojas-de-plata = final.callPackage ../pkgs/hojas-de-plata { };
  google-sans = final.callPackage ../pkgs/google-sans { };
  google-sans-flex = final.callPackage ../pkgs/google-sans-flex { };
  althea = final.callPackage ../pkgs/althea { };
  singularcard = final.callPackage ../pkgs/singularcard { };
  cider = final.callPackage ../pkgs/cider { };
  twitch-drops-miner = final.callPackage ../pkgs/twitch-drops-miner { };
  auto-rob = final.callPackage ../pkgs/auto-rob { };
  calcite-nightly = final.callPackage ../pkgs/calcite { src = inputs.calcite-src; };
  calcite-latest = final.callPackage ../pkgs/calcite { src = inputs.calcite-latest-src; };
  # Compatibility name for existing configurations and scripts.
  calcite = final.calcite-nightly;
  calcite-fork = final.calcite-nightly.override { src = inputs.calcite-fork-src; };
  kde-craft = final.callPackage ../pkgs/kde-craft { };
  sweetpad = final.callPackage ../pkgs/sweetpad { };
  sweetpad-vscode = final.callPackage ../pkgs/sweetpad-vscode { };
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
    ../pkgs/discordchatexporter/cli-deps.json).overrideAttrs (_: {
    # SQLite and HttpCloak add native libraries; only wrap the CLI itself.
    dotnetExecutables = [ "DiscordChatExporter.Cli" ];
  });
  discordchatexporter-desktop = (discordChatExporterFork prev.discordchatexporter-desktop
    ../pkgs/discordchatexporter/desktop-deps.json).overrideAttrs (_: {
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
    else inputs.nix-index.packages.${system}.default.overrideAttrs (old: {
      nativeBuildInputs = final.lib.unique ((old.nativeBuildInputs or []) ++ [ final.pkg-config ]);
      buildInputs = final.lib.unique ((old.buildInputs or []) ++ [ final.zstd ]);
    });

  # Interim until nixpkgs PR merges — github:Nytelife26/nixpkgs/helium/init
  helium = inputs.helium.legacyPackages.${system}.helium;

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
}
