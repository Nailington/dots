{ config, lib, pkgs, ... }:

{
  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "nix-cache-build";
      runtimeInputs = [ pkgs.systemd ];
      text = ''
        case "$#:$*" in
          0:) unit=nix-cache-build.service ;;
          1:--skip-custard) unit=nix-cache-build-skip-custard.service ;;
          1:--help|1:-h) echo 'Usage: nix-cache-build [--skip-custard]'; exit 0 ;;
          *) echo 'Usage: nix-cache-build [--skip-custard]' >&2; exit 2 ;;
        esac
        exec /run/wrappers/bin/sudo systemctl start --no-block "$unit"
      '';
    })
    (pkgs.writeShellApplication {
      name = "nix-cache-logs";
      runtimeInputs = [ pkgs.systemd ];
      text = ''
        if [ "$#" -eq 0 ]; then
          set -- --follow
        fi
        exec journalctl \
          --unit=nix-flake-update.service \
          --unit=nix-flake-update-skip-custard.service \
          --unit=nix-flake-update-no-triage.service \
          --unit=nix-flake-update-skip-custard-no-triage.service \
          --unit=nix-flake-update-triage.service \
          --unit=nix-cache-build.service \
          --unit=nix-cache-build-skip-custard.service \
          --unit=nix-cache-refresh.service \
          --unit=nix-cache-refresh-skip-custard.service \
          --unit=nix-cache-refresh-no-triage.service \
          --unit=nix-cache-refresh-skip-custard-no-triage.service \
          --unit=nix-cache-scheduled.service \
          "$@"
      '';
    })
  ];

  # Keep existing log/GC-root paths while placing run state on the data disk.
  fileSystems."/var/lib/nix-cache-build" = {
    device = "/mnt/storage/nix-automation/cache-build";
    fsType = "none";
    options = [ "bind" ];
    depends = [ "/mnt/storage" ];
  };
  # Build main independently; the scheduled flow runs updates first when due.
  # Each output link is a GC root; retain three successful revisions per host.
  systemd.services = (lib.genAttrs [ "nix-cache-build" "nix-cache-build-skip-custard" ] (name:
  let
    targets = if name == "nix-cache-build-skip-custard"
      then [ "roundabout" "abacab" ]
      else [ "roundabout" "custard" ];
  in {
    description = "Prebuild ${lib.concatStringsSep " and " targets} for abacab's binary cache";
    wants = [ "network-online.target" ];
    after = [
      "network-online.target"
      "nix-flake-update.service"
      "nix-flake-update-skip-custard.service"
      "nix-flake-update-no-triage.service"
      "nix-flake-update-skip-custard-no-triage.service"
      "nix-flake-update-triage.service"
    ];
    path = [
      pkgs.git pkgs.gh pkgs.nix pkgs.coreutils pkgs.findutils pkgs.util-linux
    ];
    environment.HOME = "/var/lib/nix-cache-build";
    environment.TMPDIR = "/var/lib/nix-automation-tmp";
    environment.NO_COLOR = "1";
    unitConfig.RequiresMountsFor = [ "/var/lib/nix-cache-build" "/var/lib/nix-automation-tmp" ];
    serviceConfig = {
      Type = "oneshot";
      User = "potter";
      Group = "users";
      StateDirectory = "nix-cache-build";
      WorkingDirectory = "/var/lib/nix-cache-build";
      LoadCredential = "github-token:${config.age.secrets.github-automation.path}";
      Nice = 10;
      IOSchedulingClass = "idle";
      TimeoutStartSec = "infinity";
    };
    script = ''
      set -euo pipefail
      exec 9>build.lock
      flock 9
      token=$(cat "$CREDENTIALS_DIRECTORY/github-token")
      pending=$(GH_TOKEN="$token" gh pr list --repo Nailington/dots --base main --state open \
        --json headRefName,url \
        --jq '.[] | select(.headRefName | startswith("automation/flake-update-")) | .url')
      if [ -n "$pending" ]; then
        echo "An update PR still needs attention; blocking this build: $pending" >&2
        exit 1
      fi
      if [ ! -d checkout/.git ]; then
        git clone --depth 1 --branch main https://github.com/Nailington/dots.git checkout
      fi
      git -C checkout fetch --depth 1 origin main
      git -C checkout checkout --detach FETCH_HEAD
      revision=$(git -C checkout rev-parse HEAD)
      stamp=$(date -u +%Y%m%dT%H%M%S%N)
      report_build_failure() {
        local target="$1" title issue token body
        title="Cache build failed: $target at $revision"
        token=$(cat "$CREDENTIALS_DIRECTORY/github-token") || return 1
        issue=$(GH_TOKEN="$token" gh issue list --repo Nailington/dots --state open \
          --search "\"$title\" in:title" --json number --jq '.[0].number // empty') || return 1
        if [ -n "$issue" ]; then
          echo "Build failure already reported in issue #$issue; not tagging again."
          return 0
        fi
        body="$PWD/build-failure-$target-$revision.md"
        {
          printf '@HammerPot @Nailington — please review this failed cache build.\n\n'
          printf 'Build target: %s\nCommit: https://github.com/Nailington/dots/commit/%s\n' "$target" "$revision"
          printf '\nThe system was not activated. Previous successful cache roots are preserved.\n'
          printf '\nLogs on abacab: sudo journalctl -u ${name}.service\n'
        } > "$body"
        GH_TOKEN="$token" gh issue create --repo Nailington/dots --title "$title" \
          --body-file "$body" --assignee HammerPot --assignee Nailington
      }
      failed=0
      for target in ${lib.escapeShellArgs targets}; do
        roots="roots/$target"
        installable="./checkout#nixosConfigurations.$target.config.system.build.toplevel"
        mkdir -p "$roots"
        output="$PWD/$roots/$stamp-$revision"
        printf 'Building the %s system closure at %s.\n' "$target" "$revision"
        if nix build --no-update-lock-file --max-jobs 2 --cores 3 \
          --log-format raw --print-build-logs --out-link "$output" \
          "$installable" </dev/null; then
          printf 'Finished building the %s system closure at %s.\n' "$target" "$revision"
          # Only prune this host after a successful build; failures keep old roots.
          find "$roots" -maxdepth 1 -type l -printf '%f\n' \
            | sort -r | tail -n +4 \
            | while IFS= read -r old; do rm -- "$roots/$old"; done
        else
          failed=1
          # Merged PRs cannot request another review; report a build failure as
          # an issue, once per host/revision. Successful builds never tag anyone.
          report_build_failure "$target" || echo "Could not report $target build failure to GitHub." >&2
        fi
      done
      exit "$failed"
    '';
  })) // lib.genAttrs [
    "nix-cache-scheduled"
    "nix-cache-refresh"
    "nix-cache-refresh-skip-custard"
    "nix-cache-refresh-no-triage"
    "nix-cache-refresh-skip-custard-no-triage"
  ] (name:
  let
    scheduled = name == "nix-cache-scheduled";
    suffix = lib.optionalString (lib.hasInfix "-skip-custard" name) "-skip-custard";
    updateSuffix = suffix + lib.optionalString (lib.hasSuffix "-no-triage" name) "-no-triage";
  in {
    description = if scheduled
      then "Update the flake when due, then prebuild the binary cache"
      else "Update the flake and prebuild the binary cache";
    path = [ pkgs.systemd ] ++ lib.optional scheduled pkgs.coreutils;
    unitConfig.RequiresMountsFor = [ "/var/lib/nix-flake-update" ];
    serviceConfig = {
      Type = "oneshot";
      TimeoutStartSec = "infinity";
    };
    script = ''
      set -euo pipefail
      ${if scheduled then ''
        # Sunday through Saturday, matching the updater's success marker.
        week=$(date -d "today -$(date +%w) days" +%F)
        week_file=/var/lib/nix-flake-update/last-successful-update-week
        if [ ! -f "$week_file" ] || [ "$(cat "$week_file")" != "$week" ]; then
          echo 'Starting the weekly flake update.'
          systemctl start nix-flake-update.service
        else
          echo 'The weekly flake update already succeeded. Proceeding to cache builds.'
        fi
      '' else ''
        echo 'Starting nix-flake-update${updateSuffix}.service.'
        systemctl start nix-flake-update${updateSuffix}.service
      ''}
      if [ -f /var/lib/nix-flake-update/triage.json ]; then
        echo "Triage PR remains open; skipping the separate system cache build."
        exit 0
      fi
      echo 'Starting nix-cache-build${suffix}.service.'
      systemctl start nix-cache-build${suffix}.service
    '';
  });
  systemd.timers.nix-cache-build = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      Unit = "nix-cache-scheduled.service";
      OnCalendar = "*-*-* 04:00:00";
      RandomizedDelaySec = "30m";
      Persistent = true;
    };
  };
}
