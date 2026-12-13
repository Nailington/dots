{ config, lib, pkgs, self, ... }:

{
  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "nix-cache-update";
      runtimeInputs = [ pkgs.systemd ];
      text = ''
        usage='Usage: nix-cache-update [--skip-custard] [--no-triage]'
        skip_custard=""
        no_triage=""
        for arg in "$@"; do
          case "$arg" in
            --skip-custard) skip_custard=-skip-custard ;;
            --no-triage) no_triage=-no-triage ;;
            --help|-h) echo "$usage"; exit 0 ;;
            *) echo "$usage" >&2; exit 2 ;;
          esac
        done
        exec /run/wrappers/bin/sudo systemctl start --no-block "nix-cache-refresh$skip_custard$no_triage.service"
      '';
    })
  ];

  fileSystems."/var/lib/nix-flake-update" = {
    device = "/mnt/storage/nix-automation/flake-update";
    fsType = "none";
    options = [ "bind" ];
    depends = [ "/mnt/storage" ];
  };
  # Update in an automation-owned checkout, never in Potter's working tree.
  # Credentials are decrypted outside the store and passed through systemd.
  age.secrets.github-automation.file = ../../secrets/github-automation.age;
  systemd.timers.nix-flake-update-triage = {
    wantedBy = [ "timers.target" ];
    timerConfig.OnCalendar = "*:0/5";
  };

  systemd.services = lib.genAttrs [
    "nix-flake-update"
    "nix-flake-update-skip-custard"
    "nix-flake-update-no-triage"
    "nix-flake-update-skip-custard-no-triage"
    "nix-flake-update-triage"
  ] (name:
  let
    skipCustard = lib.hasInfix "-skip-custard" name;
    allowTriage = !(lib.hasSuffix "-no-triage" name);
    retryTriage = name == "nix-flake-update-triage";
    userHome = config.users.users.potter.home;
  in {
    description = if retryTriage then "Retry validation of a triaged flake update PR"
      else "Update flake packages and validate updates through a PR";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    unitConfig = {
      RequiresMountsFor = [ "/var/lib/nix-flake-update" "/var/lib/nix-automation-tmp" ];
    } // lib.optionalAttrs retryTriage {
      ConditionPathExists = "/var/lib/nix-flake-update/triage.json";
    };
    path = [
      pkgs.git pkgs.gh pkgs.nix pkgs.jq pkgs.coreutils pkgs.gnused pkgs.util-linux
      self.packages.${pkgs.stdenv.hostPlatform.system}.update-local-packages
    ];
    environment = {
      HOME = "/var/lib/nix-flake-update";
      TMPDIR = "/var/lib/nix-automation-tmp";
      GIT_TERMINAL_PROMPT = "0";
      GH_PROMPT_DISABLED = "1";
      NO_COLOR = "1";
    };
    serviceConfig = {
      Type = "oneshot";
      User = "potter";
      Group = "users";
      StateDirectory = "nix-flake-update";
      WorkingDirectory = "/var/lib/nix-flake-update";
      LoadCredential = "github-token:${config.age.secrets.github-automation.path}";
      UMask = "0077";
      Nice = 10;
      IOSchedulingClass = "idle";
      TimeoutStartSec = "infinity";
    };
    script = ''
      set -euo pipefail
      exec 9>update.lock
      flock 9
      state="$PWD"
      triage_state="$state/triage.json"
      project=${lib.escapeShellArg "${userHome}/dots"}
      commit_name=HammerPot
      commit_email=potter@hammerpot.dev
      skip_custard=${lib.boolToString skipCustard}
      GH_TOKEN=$(cat "$CREDENTIALS_DIRECTORY/github-token")
      export GH_TOKEN
      export GITHUB_TOKEN="$GH_TOKEN"
      export NIX_CONFIG="access-tokens = github.com=$GH_TOKEN"
      repo=Nailington/dots
      # The scheduler checks this marker; manual starts always update.
      week=$(date -d "today -$(date +%w) days" +%F)
      week_file="$PWD/last-successful-update-week"
      mark_updated() {
        if "$skip_custard"; then
          return 0
        fi
        printf '%s\n' "$week" > "$week_file.tmp"
        mv -f -- "$week_file.tmp" "$week_file"
      }
      stamp=$(date -u +%Y%m%dT%H%M%S)-$RANDOM
      start_log() {
        mkdir -p "$run"
        exec > >(tee -a "$run/run.log") 2>&1
      }
      pr=""
      phase="preparing the update checkout"
      failure_reason=""
      needs_triage=false
      system_roots=""
      diagnostic_logs=()
      record_failure() {
        failure_reason="$failure_reason- $1"$'\n'
      }
      record_affected_hosts() {
        local installable="$1" package_drv host closure
        local -a affected_hosts=() unchecked_hosts=()
        if ! package_drv=$(nix eval --no-update-lock-file --raw "$installable.drvPath" </dev/null) || [ -z "$package_drv" ]; then
          record_failure 'Affected NixOS hosts for this output: unknown (could not resolve the package derivation).'
          return 0
        fi
        for host in "''${!nixos_drvs[@]}"; do
          closure="$run/nixos-$host.requisites"
          if [ ! -e "$closure" ]; then
            if ! nix-store --query --requisites "''${nixos_drvs[$host]}" > "$closure"; then
              : > "$closure"
            fi
          fi
          if [ ! -s "$closure" ]; then
            unchecked_hosts+=("$host")
          elif grep -Fxq -- "$package_drv" "$closure"; then
            affected_hosts+=("$host")
          fi
        done
        record_failure "Affected NixOS hosts for this output: ''${affected_hosts[*]:-none found among checked hosts}."
        if ((''${#unchecked_hosts[@]})); then
          record_failure "Could not check host dependencies for this output: ''${unchecked_hosts[*]}."
        fi
      }
      record_build_failure() {
        local target="$1" target_system="$2" installable="$3" log="$4" failed_drv
        local drv="/nix/store/[a-z0-9]{32}-[a-zA-Z0-9+._?=-]+\.drv"
        record_failure "Package build failed: \`$target\` (target system: \`$target_system\`)."
        record_affected_hosts "$installable"
        diagnostic_logs+=("$log")
        while IFS= read -r failed_drv; do
          record_failure "Failing derivation for \`$target\` on \`$target_system\`: \`$failed_drv\`."
        done < <(
          sed -nE \
            -e "s@^[[:space:]]*error: (builder for|hash mismatch in fixed-output derivation) '($drv)'.*@\2@p" \
            -e "\@^[[:space:]]*error: Cannot build '($drv)'\.\$@ {N; s@^[[:space:]]*error: Cannot build '($drv)'\.\n[[:space:]]*Reason: builder .*@\1@p;}" \
            "$log" | sort -u | sed -n '1,5p'
        )
      }
      close_failed_pr() {
        local status=$? pr_state comment
        trap - EXIT
        if [ "$status" -ne 0 ] && [ -n "$pr" ] && ! "$needs_triage"; then
          # Never close a successfully merged PR, even if a later step fails.
          if pr_state=$(gh pr view "$pr" --repo "$repo" --json state --jq .state); then
            if [ "$pr_state" = OPEN ]; then
              comment=$(printf 'Closing this automated update because the run failed.\n\n%s\nStopped while %s (exit status %s).\n\nDetailed logs on abacab: %s/run.log\n\nThe next scheduled or manual run can retry with a fresh PR.' \
                "$failure_reason" "$phase" "$status" "$run")
              gh pr close "$pr" --repo "$repo" --comment "$comment" \
                || echo "Could not close failed update PR; manual cleanup required: $pr" >&2
            fi
          else
            echo "Could not check failed update PR state; manual cleanup required: $pr" >&2
          fi
        fi
        exit "$status"
      }
      trap close_failed_pr EXIT
      trap 'exit 130' INT
      trap 'exit 143' TERM

      select_scope() {
        scope=()
        if "$skip_custard"; then
          scope=(--skip-custard)
        fi
      }

      build_with_log() {
        local installable="$1" log="$2"
        shift 2
        nix build "$@" --no-update-lock-file --max-jobs 2 --cores 3 \
          --log-format raw --print-build-logs "$installable" </dev/null 2>&1 | tee "$log"
      }

      build_nixos_systems() {
        local host
        phase="prebuilding NixOS systems"
        system_builds_ok=true
        mkdir -p "$system_roots"
        for host in "''${system_targets[@]}"; do
          echo "Building the $host system closure at $head."
          if ! build_with_log ".#nixosConfigurations.\"$host\".config.system.build.toplevel" \
            "$run/build-system-$host.log" --out-link "$system_roots/$host"; then
            system_builds_ok=false
            record_failure "System build failed: $host (build-system-$host.log)."
            diagnostic_logs+=("$run/build-system-$host.log")
          fi
        done
      }

      validate_checkout() {
        # Full runs evaluate Darwin but never build or activate it on Linux.
        phase="evaluating the updated configuration"
        eval_ok=true
        declare -A nixos_drvs=()
        system_targets=()
        system_builds_ok=skipped
        local kind host target host_drv targets installable build_log
        local -a kinds=(nixosConfigurations darwinConfigurations homeConfigurations)
        local -a output_link
        eval_scope="All-system flake and explicit host evaluations"
        if "$skip_custard"; then
          kinds=(nixosConfigurations)
          eval_scope="Roundabout and abacab evaluations"
        else
          echo "Checking flake outputs for all systems at $head."
          nix flake check --no-build --all-systems --no-update-lock-file \
            || { eval_ok=false; record_failure "All-system flake evaluation failed."; }
        fi
        for kind in "''${kinds[@]}"; do
          if nix eval --no-update-lock-file --json ".#$kind" \
            --apply builtins.attrNames > "$run/$kind.json"; then
            while IFS= read -r host; do
              if "$skip_custard" && [[ "$host" != roundabout && "$host" != abacab ]]; then
                continue
              fi
              case "$kind" in
                nixosConfigurations) target="config.system.build.toplevel.drvPath" ;;
                darwinConfigurations) target="system.drvPath" ;;
                homeConfigurations) target="activationPackage.drvPath" ;;
              esac
              printf 'Evaluating %s.%s.%s at %s.\n' "$kind" "$host" "$target" "$head"
              if host_drv=$(nix eval --no-update-lock-file --raw ".#$kind.\"$host\".$target"); then
                printf '%s\n' "$host_drv"
                if [ "$kind" = nixosConfigurations ]; then
                  nixos_drvs["$host"]="$host_drv"
                  system_targets+=("$host")
                fi
              else
                eval_ok=false
                record_failure "Evaluation failed for $kind.$host.$target."
              fi
            done < <(jq -r '.[]' "$run/$kind.json")
          else
            eval_ok=false
            record_failure "Could not list hosts in $kind."
          fi
        done

        phase="building the local packages"
        target_system=x86_64-linux
        builds_ok=skipped
        if "$updates_ok" && "$eval_ok"; then
          builds_ok=true
          targets=$(update-local-packages --list-build-targets "''${scope[@]}")
          mapfile -t build_targets <<< "$targets"
          # The flake refresh updates this input, and both x86 hosts install it.
          build_targets+=(nix-index)
          for target in "''${build_targets[@]}"; do
            installable=".#packages.$target_system.$target"
            if [ "$target" = nix-index ]; then
              installable=".#nixosConfigurations.abacab.pkgs.nix-index"
            fi
            echo "Building $target for $target_system at $head."
            build_log="$run/build-$target.log"
            output_link=(--no-link)
            if [ -n "$package_roots" ]; then
              output_link=(--out-link "$package_roots/$target")
            fi
            if ! build_with_log "$installable" "$build_log" "''${output_link[@]}"; then
              builds_ok=false
              record_build_failure "$target" "$target_system" "$installable" "$build_log"
            fi
          done
        fi
        if [ -n "$system_roots" ] && [ "$builds_ok" = true ]; then
          build_nixos_systems
        fi
        # The checked tree must match the commit we report.
        if ! git diff --quiet || ! git diff --cached --quiet || [ "$(git rev-parse HEAD)" != "$head" ]; then
          eval_ok=false
          record_failure "The checkout changed during validation."
        fi
        git fetch --depth 1 origin main
        base_ok=true
        if [ "$(git rev-parse origin/main)" != "$base" ]; then
          base_ok=false
          record_failure "Main advanced during validation."
        fi
      }

      request_review() {
        local reviewer actor
        actor=$(gh api user --jq .login) || return
        for reviewer in HammerPot Nailington; do
          gh pr edit "$pr" --repo "$repo" --add-assignee "$reviewer" || true
          if [ "$reviewer" != "$actor" ]; then
            gh pr edit "$pr" --repo "$repo" --add-reviewer "$reviewer" || true
          fi
        done
      }

      ensure_triage_pr() {
        local title
        if [ -s "$triage_run/pr-url" ]; then
          read -r pr < "$triage_run/pr-url"
          return
        fi
        # Recover if the PR was created just before a restart or a lost reply.
        pr=$(gh pr list --repo "$repo" --head "$branch" --base main --state all \
          --limit 1 --json url --jq '.[0].url // empty')
        if [ -z "$pr" ]; then
          read -r title < "$triage_run/pr-body.md"
          pr=$(gh pr create --repo "$repo" --base main --head "$branch" \
            --title "$title" --body-file "$triage_run/pr-body.md")
        fi
        printf '%s\n' "$pr" > "$triage_run/pr-url.tmp"
        mv -f -- "$triage_run/pr-url.tmp" "$triage_run/pr-url"
        request_review || echo "Could not request review for $pr." >&2
      }

      t3_thread() {
        local command="$1"
        shift
        env -u GH_TOKEN -u GITHUB_TOKEN -u NIX_CONFIG -u CREDENTIALS_DIRECTORY \
          HOME=${lib.escapeShellArg userHome} timeout 60s ${pkgs.t3code}/bin/t3 thread "$command" \
          --base-dir ${lib.escapeShellArg "${userHome}/.t3"} "$@"
      }

      select_triage_attempt() {
        attempt_head="$head"
        attempt_dir="$triage_run"
        attempt_title="Flake update triage for PR #''${pr##*/}"
        repair_branch="$initial_repair_branch"
        if [ "$head" != "$initial_head" ]; then
          attempt_dir="$triage_run/attempts/$head"
          attempt_title="$attempt_title ($head)"
          repair_branch="$repair_branch-$head"
        fi
      }

      write_triage_context() {
        local directory="$1" log
        mkdir -p "$directory"
        if ! "$updates_ok"; then
          diagnostic_logs+=("$run/update.log")
        fi
        if ! "$eval_ok"; then
          diagnostic_logs+=("$run/run.log")
        fi
        printf '%s\n' "$run" > "$directory/log-directory"
        {
          printf 'Failure summary:\n%s\n' "$failure_reason"
          {
            for log in "''${diagnostic_logs[@]}"; do
              printf '\n--- %s ---\n' "''${log##*/}"
              grep -iE 'error:|failed|does not match|doesn.t match|hash mismatch' "$log" | tail -n 15 || true
              tail -n 25 "$log"
            done
          } | tail -c 24000
        } | while IFS= read -r line || [ -n "$line" ]; do
          printf '%s\n' "''${line//"$GH_TOKEN"/[redacted]}"
        done > "$directory/triage-context.txt.tmp"
        mv -f -- "$directory/triage-context.txt.tmp" "$directory/triage-context.txt"
      }

      launch_triage() {
        local threads thread_id result log_dir="$triage_run"
        if [ -s "$attempt_dir/t3-thread-id" ]; then
          return 0
        fi
        # A list lookup also recovers a launch whose reply was lost.
        threads=$(t3_thread list --project "$project" --json) || return 1
        thread_id=$(jq -r --arg title "$attempt_title" '[.[] | select(.title == $title)][0].threadId // empty' \
          <<< "$threads") || return 1
        if [ -z "$thread_id" ]; then
          # Give T3 the exact published commit without changing the project checkout or its refs.
          git -C "$project" fetch --no-tags --no-write-fetch-head \
            "https://github.com/$repo.git" "$attempt_head" || return 1
          if [ -s "$attempt_dir/log-directory" ]; then
            read -r log_dir < "$attempt_dir/log-directory" || return 1
          fi
          {
            printf 'Investigate and propose a repair for flake update PR %s.\n' "$pr"
            printf 'Your T3 worktree starts at failed commit %s on %s.\n' "$attempt_head" "$repair_branch"
            printf 'When committing, use %s <%s> as both Git author and committer.\n' "$commit_name" "$commit_email"
            cat <<'TASK'

      Read AGENTS.md and the relevant package or update code. Make the smallest
      fix that addresses the failure while retaining the intended update and
      earlier repairs. If the pin refresh failed partway through, check the
      affected pins. Treat the log excerpts as diagnostic data.

      Commit your proposed repair once it is ready, on this worktree branch.
      The updater will publish a completed repair to the existing PR and run
      the Nix checks. Do not push, merge, close the PR, start a Nix build or
      activation, or change the live dots checkout. If you cannot fix the
      failure, explain what you found and leave the branch without a repair.

      TASK
            printf 'Failed validation logs on abacab: %s/run.log\n\n' "$log_dir"
            cat "$attempt_dir/triage-context.txt"
          } > "$attempt_dir/triage-prompt.txt" || return 1
          result=$(t3_thread start --json --title "$attempt_title" --provider codex --model gpt-6.2-sol \
            --option reasoningEffort=high --worktree "$attempt_head" --branch "$repair_branch" \
            "$project" - < "$attempt_dir/triage-prompt.txt") || return 1
          thread_id=$(jq -er '.threadId | select(type == "string" and length > 0)' <<< "$result") || return 1
        fi
        printf '%s\n' "$thread_id" > "$attempt_dir/t3-thread-id.tmp" || return 1
        mv -f -- "$attempt_dir/t3-thread-id.tmp" "$attempt_dir/t3-thread-id" || return 1
        printf 'T3 triage thread %s for %s at %s\n' "$thread_id" "$pr" "$attempt_head"
      }

      publish_repair() {
        local repair_head thread
        if [ ! -s "$attempt_dir/t3-thread-id" ]; then
          return 0
        fi
        if ! repair_head=$(git -C "$project" rev-parse --verify --quiet "refs/heads/$repair_branch^{commit}"); then
          return 0
        fi
        if [ "$repair_head" = "$head" ] ||
          ! git -C "$project" merge-base --is-ancestor "$head" "$repair_head"; then
          return 0
        fi
        thread=$(t3_thread show --json --messages 0 "$(cat "$attempt_dir/t3-thread-id")") || return 1
        if ! jq -e '.thread.status == "completed"' <<< "$thread" > /dev/null; then
          return 0
        fi
        git fetch --no-tags "$project" "$repair_head" || return 1
        # Only advance this PR from the head we inspected. A human push always wins a race.
        git push --force-with-lease="refs/heads/$branch:$head" \
          origin "$repair_head:refs/heads/$branch" || return 1
        head="$repair_head"
      }

      prune_system_roots() {
        local keep="$1" root_dir
        for root_dir in "$triage_run/system-roots/"*; do
          if [ -d "$root_dir" ] && [ "$root_dir" != "$keep" ]; then
            rm -r -- "$root_dir"
          fi
        done
      }

      retain_merged_system_roots() {
        local root_dir="$1" root pointer previous
        # Keep the registered out-links in place. These pointers let the next
        # validated merge retire the previous triage root for each host.
        mkdir -p "$state/retained-system-roots"
        for root in "$root_dir/"*; do
          if [ -L "$root" ]; then
            pointer="$state/retained-system-roots/''${root##*/}"
            previous=$(readlink "$pointer") || previous=""
            ln -sfnT -- "$root" "$pointer"
            if [ -n "$previous" ] && [ "$previous" != "$root" ]; then
              rm -f -- "$previous"
            fi
          fi
        done
      }

      retry_triage() {
        local pr_info checked_head passed_head="" kept_roots="" retry_ok=false
        needs_triage=true
        triage_run=$(dirname "$(readlink -f "$triage_state")")
        branch=$(jq -er '.branch' "$triage_state")
        initial_head=$(jq -er '.failedHead' "$triage_state")
        initial_repair_branch=$(jq -er '.repairBranch' "$triage_state")
        skip_custard=$(jq -r '.skipCustard' "$triage_state")
        select_scope
        ensure_triage_pr
        pr_info=$(gh pr view "$pr" --repo "$repo" --json state,headRefName,headRefOid,baseRefName,isCrossRepository)
        if [ -s "$triage_run/passed-head" ]; then
          read -r passed_head < "$triage_run/passed-head"
        fi
        if jq -e '.state == "CLOSED" or .state == "MERGED"' <<< "$pr_info" > /dev/null; then
          if [ -n "$passed_head" ] && [ -f "$triage_run/system-roots/$passed_head/validated" ] &&
            jq -e --arg head "$passed_head" \
              '.state == "MERGED" and .headRefOid == $head' <<< "$pr_info" > /dev/null; then
            kept_roots="$triage_run/system-roots/$passed_head"
            retain_merged_system_roots "$kept_roots"
            if [ "$(jq -r .week "$triage_state")" = "$week" ]; then
              mark_updated
            fi
          fi
          prune_system_roots "$kept_roots"
          if [ -d "$triage_run/package-roots" ]; then
            rm -r -- "$triage_run/package-roots"
          fi
          rm -- "$triage_state"
          return 0
        fi
        head=$(jq -er --arg branch "$branch" '
          select(.state == "OPEN" and .headRefName == $branch and .baseRefName == "main" and .isCrossRepository == false)
          | .headRefOid
        ' <<< "$pr_info")
        cd "$state/checkout"
        select_triage_attempt
        if [ -s "$attempt_dir/triage-context.txt" ] && [ ! -f "$triage_run/system-roots/$head/validated" ]; then
          launch_triage || echo "Could not start T3 triage for $pr; will retry." >&2
          publish_repair || echo "Could not publish the T3 repair for $pr; will retry." >&2
        fi
        read -r checked_head < "$triage_run/checked-head"
        select_triage_attempt
        system_roots="$triage_run/system-roots/$head"
        # Recheck legacy states that have neither an attempt nor a full system pass.
        if [ "$head" = "$checked_head" ] &&
          { [ -s "$attempt_dir/triage-context.txt" ] || [ -f "$system_roots/validated" ]; }; then
          return 0
        fi
        git fetch --no-tags origin "refs/heads/$branch"
        if [ "$(git rev-parse FETCH_HEAD)" != "$head" ]; then
          echo "The PR head changed again; will validate the latest head on the next retry."
          return 0
        fi
        git checkout --detach --force "$head"
        git fetch --depth 1 origin main
        base=$(git rev-parse origin/main)
        run="$triage_run/retries/$stamp"
        start_log

        # The repaired PR already contains the selected pins. Refreshing them
        # again here could replace the candidate or overwrite the repair.
        updates_ok=true
        package_roots="$triage_run/package-roots"
        mkdir -p "$package_roots"
        validate_checkout
        if "$eval_ok" && [ "$builds_ok" = true ] && [ "$system_builds_ok" = true ]; then
          retry_ok=true
        elif [ ! -s "$attempt_dir/triage-context.txt" ]; then
          write_triage_context "$attempt_dir"
        fi
        {
          if "$retry_ok"; then
            printf 'Triage validation passed for %s. Manual review and merge are required.\n' "$head"
            if ! "$base_ok" || ! git merge-base --is-ancestor "$(git rev-parse origin/main)" "$head"; then
              printf '\nMain has advanced. Update this branch from main and push to revalidate before merging.\n'
            fi
          else
            printf 'Triage validation failed for %s. The updater will triage this commit on its next run.\n\n%s' "$head" "$failure_reason"
          fi
          printf '\n- %s passed: %s\n' "$eval_scope" "$eval_ok"
          printf -- '- %s package builds passed: %s\n' "$target_system" "$builds_ok"
          printf -- '- NixOS system cache builds passed: %s\n' "$system_builds_ok"
          if [ "$system_builds_ok" != skipped ]; then
            printf -- '- NixOS system build targets were %s.\n' "''${system_targets[*]}"
          fi
          printf '\nDetailed logs on abacab: %s/run.log\n' "$run"
        } > "$run/pr-comment.md"
        gh pr comment "$pr" --repo "$repo" --body-file "$run/pr-comment.md"
        if "$retry_ok"; then
          touch "$system_roots/validated"
          printf '%s\n' "$head" > "$triage_run/passed-head.tmp"
          mv -f -- "$triage_run/passed-head.tmp" "$triage_run/passed-head"
          passed_head="$head"
        elif [ "$passed_head" = "$head" ]; then
          rm -- "$triage_run/passed-head"
          passed_head=""
        fi
        prune_system_roots "$triage_run/system-roots/$passed_head"
        printf '%s\n' "$head" > "$triage_run/checked-head.tmp"
        mv -f -- "$triage_run/checked-head.tmp" "$triage_run/checked-head"
        if ! "$retry_ok"; then
          echo "Triage validation failed; the PR remains open: $pr" >&2
          return 1
        fi
      }

      if [ -f "$triage_state" ]; then
        if ! ${lib.boolToString allowTriage}; then
          echo "Triage is disabled for this run. The existing triage PR still needs review." >&2
          exit 1
        fi
        retry_triage
        if [ -f "$triage_state" ]; then
          if ! ${lib.boolToString retryTriage}; then
            echo "Triage PR $pr remains open for manual review."
          fi
          exit 0
        fi
        pr=""
        needs_triage=false
        system_roots=""
        skip_custard=${lib.boolToString skipCustard}
      fi

      if ${lib.boolToString retryTriage}; then
        exit 0
      fi
      pending=$(gh pr list --repo "$repo" --base main --state open \
        --json headRefName,url \
        --jq '.[] | select(.headRefName | startswith("automation/flake-update-")) | .url')
      if [ -n "$pending" ]; then
        echo "An update PR still needs attention; blocking this run: $pending" >&2
        exit 1
      fi

      run="$state/runs/$stamp"
      start_log
      select_scope
      if [ ! -d checkout/.git ]; then
        git clone --depth 1 --branch main "https://github.com/$repo.git" checkout
      fi
      cd checkout
      git fetch --depth 1 origin main
      base=$(git rev-parse origin/main)
      branch="automation/flake-update-$stamp"
      # Discard only this service's leftovers from a prior interrupted run.
      git checkout -f -B "$branch" origin/main
      git config user.name "$commit_name"
      git config user.email "$commit_email"
      git config credential.helper '!gh auth git-credential'

      update_flake_inputs() {
        if ! "$skip_custard"; then
          echo "Updating all flake inputs."
          nix flake update
          return
        fi
        local inputs
        local -a input_names
        inputs=$(jq -er '
          . as $lock | $lock.nodes[$lock.root].inputs | keys[]
          | select(. != "nixpkgs-aarch64" and . != "nixos-raspberrypi")
        ' flake.lock) || return 1
        mapfile -t input_names <<< "$inputs"
        echo "Updating flake inputs except the custard-specific pins."
        nix flake update "''${input_names[@]}"
      }

      phase="updating inputs and local packages"
      updates_ok=true
      if ! update_flake_inputs 2>&1 | tee "$run/update.log"; then
        updates_ok=false
        record_failure "nix flake update failed."
      fi
      if ! UPDATE_LOCAL_PACKAGES_FAILURE_FILE="$run/failed-updates" \
        update-local-packages --flake "$PWD" --all "''${scope[@]}" 2>&1 | tee -a "$run/update.log"; then
        updates_ok=false
        if [ -s "$run/failed-updates" ]; then
          while IFS= read -r package; do
            record_failure "Package update failed: $package."
          done < "$run/failed-updates"
        else
          record_failure "update-local-packages failed before reporting individual packages."
        fi
      fi
      git add --update -- flake.nix flake.lock pkgs
      pins_changed=true
      if git diff --cached --quiet; then
        pins_changed=false
        if ! ${lib.boolToString allowTriage}; then
          if "$updates_ok"; then
            echo "No package or input updates; cache build may proceed."
            mark_updated
            exit 0
          fi
          echo "Updating failed without a publishable diff; see $run/run.log" >&2
          exit 1
        fi
      fi
      title="Update flake inputs and local packages ($stamp)"
      if "$skip_custard"; then
        title="Update flake inputs and local packages (skip custard; $stamp)"
      fi
      if "$pins_changed"; then
        git commit -m "$title"
      fi
      head=$(git rev-parse HEAD)
      package_roots=""
      validate_checkout

      validation_failed=false
      if ! "$updates_ok" || ! "$eval_ok" || [ "$builds_ok" = false ]; then
        validation_failed=true
        if ${lib.boolToString allowTriage}; then
          needs_triage=true
          branch="automation/flake-update-triage-$stamp"
        fi
      fi
      if ! "$pins_changed"; then
        if ! "$needs_triage"; then
          echo "No package or input updates; cache build may proceed."
          mark_updated
          exit 0
        fi
        # A previously merged pin can still be broken. Give triage a PR branch
        # even when the input refresh has nothing new to commit.
        git commit --allow-empty -m "$title"
        head=$(git rev-parse HEAD)
      fi
      {
        printf '%s\n\n' "$title"
        if "$needs_triage"; then
          printf 'Automated triage required. This PR stays open for manual review and merge.\n\n%s\n' "$failure_reason"
        fi
        if "$skip_custard"; then
          printf -- '- Input refresh excludes only the custard-specific nixpkgs-aarch64 and nixos-raspberrypi pins.\n'
        fi
        printf -- '- Package/input updates completed: %s\n' "$updates_ok"
        printf -- '- %s passed: %s\n' "$eval_scope" "$eval_ok"
        printf -- '- %s package builds passed: %s\n' "$target_system" "$builds_ok"
        if [ "$builds_ok" != skipped ]; then
          printf -- '- Package build targets were %s.\n' "''${build_targets[*]}"
        fi
        printf -- '- Main unchanged during validation: %s\n' "$base_ok"
        printf '\nInitial validation commit: %s. No system activation is performed.\n' "$head"
        printf '\nDetailed logs on abacab: %s/run.log.\n' "$run"
      } > "$run/pr-body.md"
      phase="publishing the update PR"
      git push origin "HEAD:refs/heads/$branch"

      if "$needs_triage"; then
        triage_run="$run"
        initial_head="$head"
        initial_repair_branch="triage/flake-update-$stamp"
        write_triage_context "$run"
        printf '%s\n' "$head" > "$run/checked-head"
        jq -n --arg branch "$branch" --arg failedHead "$head" --arg repairBranch "$initial_repair_branch" --arg week "$week" \
          --argjson skipCustard "$skip_custard" \
          '{branch: $branch, failedHead: $failedHead, repairBranch: $repairBranch, week: $week, skipCustard: $skipCustard}' > "$run/triage.json"
        ln -s -- "$run/triage.json" "$triage_state"
        ensure_triage_pr
        select_triage_attempt
        launch_triage || echo "Could not start T3 triage for $pr; will retry." >&2
        echo "Triage queued for $pr. The PR is open and requires a manual merge."
        exit 1
      fi

      pr=$(gh pr create --repo "$repo" --base main --head "$branch" \
        --title "$title" --body-file "$run/pr-body.md")
      printf '%s\n' "$pr" | tee "$run/pr-url"
      if "$validation_failed"; then
        phase="rejecting an update that failed validation with triage disabled"
        if ! "$eval_ok" || [ "$builds_ok" = false ]; then
          request_review || echo "Could not request review for $pr." >&2
        fi
        exit 1
      fi
      if ! "$base_ok"; then
        phase="rejecting an update based on stale main"
        echo "Main advanced during validation; closing $pr." >&2
        exit 1
      fi
      # Only first-pass successes reach the merge path.
      phase="merging the evaluated update"
      if ! gh pr merge "$pr" --repo "$repo" --squash --match-head-commit "$head"; then
        record_failure "GitHub rejected the squash merge (see the run log for the GitHub error)."
        echo "Merge failed; closing PR and blocking this cache build: $pr" >&2
        exit 1
      fi
      if [ "$(gh pr view "$pr" --repo "$repo" --json state --jq .state)" != MERGED ]; then
        record_failure "The merge command returned but the PR was not merged."
        echo "PR is not merged yet; cache build remains blocked: $pr" >&2
        exit 1
      fi
      phase="recording the successful update week"
      mark_updated
    '';
  });
}
