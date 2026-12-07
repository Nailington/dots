# Run the key sync BEFORE nh builds/applies the configuration, so it sees fresh keys.
# os switch/boot/test and darwin switch can therefore re-encrypt, commit and push.
# SYNC_AGE_DONE prevents repeated syncs in the same inherited environment.
# See docs/agents/secrets-and-ssh.md.
{ pkgs, syncAgeRecipientsText }:
let
  sync-age-recipients = pkgs.writeShellApplication {
    name = "sync-age-recipients";
    runtimeInputs = with pkgs; [
      age
      curl
      git
      openssh
      nix
      python3
      findutils
      coreutils
      diffutils
    ];
    text = syncAgeRecipientsText;
  };
in
{
  inherit sync-age-recipients;
  nh = pkgs.writeShellApplication {
    name = "nh";
    runtimeInputs = [ sync-age-recipients ];
    text = ''
      if [[ -z "''${SYNC_AGE_DONE:-}" ]]; then
        case "''${1:-} ''${2:-}" in
          "os switch" | "os boot" | "os test" | "darwin switch")
            export SYNC_AGE_DONE=1
            sync-age-recipients || exit $?
            ;;
        esac
      fi

      # /etc follows live activation. Select from the system that actually booted.
      if [[ ''${1:-} == os && ''${2:-} == switch &&
            -r /run/booted-system/etc/roundabout-boot-mode ]]; then
        select_booted_mode=true
        for arg in "''${@:3}"; do
          case "$arg" in
            --) break ;;
            -s* | -S | --specialisation | --specialisation=* | --no-specialisation | --target-host | --target-host=*)
              select_booted_mode=false
              break
              ;;
          esac
        done
        if "$select_booted_mode"; then
          case "$(< /run/booted-system/etc/roundabout-boot-mode)" in
            normal) set -- os switch --no-specialisation "''${@:3}" ;;
            eac) set -- os switch --specialisation eac "''${@:3}" ;;
          esac
        fi
      fi

      exec ${pkgs.lib.getExe pkgs.nh} "$@"
    '';
  };
}
