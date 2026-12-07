{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.programs.acer-sense;
  acerCtl = pkgs.writeShellScriptBin "acer-ctl" (builtins.readFile ./acer-ctl.sh);
in
{
  # Privileged helper for the DankMaterialShell acerSense plugin.
  # Do not run the plugin's helper/install.sh on NixOS.
  options.programs.acer-sense = {
    enable = mkEnableOption "DMS acerSense acer-ctl helper (NOPASSWD sysfs writes)";
    firmwarePlugin.enable = mkEnableOption "DMS Acer Firmware plugin for the stock Acer driver";
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [ acerCtl ];

    # QML hardcodes `sudo -n /usr/local/bin/acer-ctl`.
    security.sudo.extraRules = [
      {
        groups = [ "wheel" ];
        commands = [
          {
            command = "/usr/local/bin/acer-ctl";
            options = [ "NOPASSWD" ];
          }
        ];
      }
    ];

    systemd.tmpfiles.rules = [
      "d /usr/local/bin 0755 root root -"
      "L+ /usr/local/bin/acer-ctl - - - - ${lib.getExe acerCtl}"
    ];

    environment.etc = mkIf cfg.firmwarePlugin.enable {
      "xdg/quickshell/dms-plugins/acerFirmware/plugin.json".text = builtins.toJSON {
        id = "acerFirmware";
        name = "Acer Firmware";
        description = "Choose Acer power profiles and fan modes using the stock driver.";
        version = "1.0.0";
        type = "widget";
        capabilities = [ "dankbar-widget" ];
        component = "./AcerFirmwareWidget.qml";
        icon = "mode_fan";
        permissions = [ "process" ];
      };
      "xdg/quickshell/dms-plugins/acerFirmware/AcerFirmwareWidget.qml".source = ./AcerFirmwareWidget.qml;
    };
  };
}
