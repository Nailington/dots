{ config, inputs, pkgs, ... }:

let
  wowForeverDir = "%h/.local/share/Steam/steamapps/compatdata/3981450589/pfx/drive_c/Program Files (x86)/World of Warcraft/_forever_";
  ahprice = pkgs.runCommand "ahprice-helper" { } ''
    mkdir -p "$out"
    cp -R ${inputs.ahprice}/server "$out/server"
    chmod u+w "$out/server/ahprice/runtime.py"
    # The helper is a Nix store build and WoWUp manages the addon.
    substituteInPlace "$out/server/ahprice/runtime.py" \
      --replace-fail 'def updates_allowed() -> bool:' \
      $'def updates_allowed() -> bool:\n    if not os.access(config.SERVER_DIR, os.W_OK):\n        return False'
  '';
in
{
  imports = [
    ./bt51-pointer-bridge.nix # This laptop's Bluetooth mouse buttons.
    ../../modules/home/common.nix
    ../../modules/home/desktop.nix
    ../../modules/home/niri
    ../../modules/home/kitty
    # ../../modules/home/hyprland  # Hyprland session — enable later / other hosts
    ../../modules/home/kde-apps.nix # without Plasma DE; skip if using modules/nixos/plasma.nix
    ../../modules/home/gaming.nix
    ../../modules/home/creative.nix
    ../../modules/home/spicetify.nix
    ../../modules/home/dev-tui.nix
    ../../modules/home/dev-gui.nix
    ../../modules/home/kde-craft.nix
    ../../modules/home/osx-kvm # macOS guest on NixOS via KVM — not nix-darwin
  ];

  # Laptop/external-monitor modes belong to roundabout, not every niri host.
  xdg.configFile."niri/dms/outputs.kdl".source = config.lib.file.mkOutOfStoreSymlink (
    "${config.potter.flakeDirectory}/hosts/roundabout/outputs.kdl"
  );

  programs.osx-kvm = {
    enable = true;
    resolution = "1920x1080";
  };

  systemd.user.services.ahprice = {
    Unit.Description = "AHPrice helper for WoW Forever";
    Service = {
      WorkingDirectory = wowForeverDir;
      ExecStart = "${pkgs.python3}/bin/python3 -u ${ahprice}/server/ahprice_server.py";
      Environment = [
        "\"AHPRICE_GAME_ROOT=${wowForeverDir}\""
        "AHPRICE_HOST=127.0.0.1"
      ];
      Restart = "on-failure";
      RestartSec = "15s";
    };
    Install.WantedBy = [ "default.target" ];
  };

  # Bind the background T3 server to roundabout's Tailscale address.
  xdg.configFile."systemd/user/t3code.service.d/host.conf".text = ''
    [Service]
    Environment="T3CODE_HOME=%h/.t3"
    Environment="T3CODE_HOST=100.67.7.114"
    Environment="T3CODE_PORT=3773"
  '';

  home.packages = [
    inputs.app-store-connect-cli.packages.${pkgs.stdenv.hostPlatform.system}.asc
  ];
}
