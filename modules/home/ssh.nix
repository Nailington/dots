{ pkgs, lib, ... }:

{
  # Shared SSH client — Linux common.nix and Darwin home. No Linux-only packages.
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      "*" = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        AddKeysToAgent = "yes";
        UseKeychain = "yes";
      };
      "hammerpot" = {
        HostName = "hammerpot-server";
        IdentityFile = "~/.ssh/ssh-key-2024-11-04.key";
        User = "ubuntu";
      };
      "crack" = {
        IdentityFile = "~/.ssh/oracle.key";
        User = "ubuntu";
      };
      "abacab" = {
        HostName = "abacab";
        IdentityFile = "~/.ssh/id_ed25519";
        User = "potter";
      };
      "custard" = {
        HostName = "custard";
        IdentityFile = "~/.ssh/id_ed25519";
        User = "potter";
      };
      "ewbtciast" = {
        HostName = "ewbtciast";
        IdentityFile = "~/.ssh/id_ed25519";
        User = "potter";
      };
      "flying" = {
        HostName = "flying.taila8a640.ts.net";
        IdentityFile = "~/.ssh/id_ed25519";
        User = "potter";
      };
      "osx-kvm" = {
        HostName = "roundabout";
        Port = 10022;
        User = "potter";
      };
    };
  };
}
