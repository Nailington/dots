{ pkgs, inputs, config, ... }:

let
  inherit
    (import ../../pkgs/nh-wrapped.nix {
      inherit pkgs;
      syncAgeRecipientsText = builtins.readFile ../../scripts/sync-age-recipients.sh;
    })
    nh
    sync-age-recipients
    ;
in
{
  imports = [
    inputs.nix-homebrew.darwinModules.nix-homebrew
    ./ssh.nix
  ];

  programs.zsh.enable = true;

  environment.etc."codex/config.toml".text = ''
    [features.code_mode]
    enabled = true
  '';

  environment.systemPackages = [
    pkgs.vim
    pkgs.git
    pkgs.wget
    pkgs.curl
    pkgs.age
    pkgs.btop
    pkgs.gh
    pkgs.cursor-cli
    pkgs.code-cursor
    pkgs.fastfetch
    nh
    sync-age-recipients
  ];

  nix-homebrew = {
    enable = true;
    # Rosetta's prefix is Apple Silicon only; this is an Intel Mac.
    enableRosetta = false;
    user = "potter";
    taps = {
      "homebrew/homebrew-core" = inputs.homebrew-core;
      "homebrew/homebrew-cask" = inputs.homebrew-cask;
    };
    mutableTaps = false;
    autoMigrate = true;
  };

  homebrew = {
    enable = true;
    taps = builtins.attrNames config.nix-homebrew.taps;
    onActivation = {
      cleanup = "uninstall";
      autoUpdate = false;
      upgrade = false;
    };
    brews = [ ];
    casks = [ ];
  };
}
