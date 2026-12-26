# Shared potter Home Manager identity — import on every Linux potter home (NixOS or HM-only).
# Darwin sets its own identity in hosts/<name>/home.nix.
{ config, lib, ... }:

{
  options.potter.flakeDirectory = lib.mkOption {
    type = lib.types.strMatching "/.*";
    default = "${config.home.homeDirectory}/dots";
    description = "Writable local flake checkout used by mutable configuration symlinks.";
  };

  config = {
    home.username = "potter";
    home.homeDirectory = "/home/potter";
    home.stateVersion = "25.11";
    home.sessionVariables.FLAKE_ROOT = config.potter.flakeDirectory;

    # Keep agent skills in the writable checkout so every consumer that links
    # ~/.agents/skills continues to see edits immediately and Git can track
    # newly added skills. The Nix expression remains immutable in the store,
    # while the linked directory itself stays outside the store.
    home.file.".agents/skills".source = config.lib.file.mkOutOfStoreSymlink (
      "${config.potter.flakeDirectory}/.agents/skills"
    );

    home.activation.checkAgentSkillsCheckout =
      lib.hm.dag.entryBefore [ "writeBoundary" ] ''
        skills_dir=${lib.escapeShellArg "${config.potter.flakeDirectory}/.agents/skills"}
        if [ ! -d "$skills_dir" ]; then
          echo "Agent skills need a local flake checkout at $skills_dir; clone or pull the checkout before switching." >&2
          exit 1
        fi
      '';
  };
}
