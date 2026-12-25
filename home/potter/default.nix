# Shared potter Home Manager identity — import on every Linux potter home (NixOS or HM-only).
# Darwin sets its own identity in hosts/<name>/home.nix.
{ config, lib, ... }:

{
  options.potter.flakeDirectory = lib.mkOption {
    type = lib.types.strMatching "/.*";
    default = "${config.home.homeDirectory}/dots";
    description = "Writable local flake checkout used by desktop configuration symlinks.";
  };

  config = {
    home.username = "potter";
    home.homeDirectory = "/home/potter";
    home.stateVersion = "25.11";
    home.sessionVariables.FLAKE_ROOT = config.potter.flakeDirectory;
  };
}
