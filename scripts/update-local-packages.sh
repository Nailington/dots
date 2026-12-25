# Packaged with nix-update and its dependencies by flake.nix.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: update-local-packages [--flake DIR] [--build] [--skip-custard] [PACKAGE ... | --all]
       update-local-packages --list
       update-local-packages [--skip-custard] --list-build-targets

Update local GitHub package pins and source/dependency hashes using nix-update.
Kolf and Nyx EAC update their flake input locks.
Calcite updates its source lock and the Calx and Wasmtime fixed-output hashes.
With no package names, update all supported packages. Run in the flake checkout
(or use --flake DIR or NH_FLAKE). This edits files; review the diff and switch
with nh afterwards. It does not commit, push, or switch the system.
Progress, commands, download logs, elapsed times, and file changes are printed.

--build       Also build each updated package.
--skip-custard Skip ARM downloads for multi-arch packages (Codex, Twitch Drops Miner).
--list        Show supported packages and their update policies.
--list-build-targets  Print selected x86_64-linux flake outputs, one per line.
--all         Update all supported packages.
--flake DIR   Local flake checkout to edit.
--help        Show this help.

google-sans-flex is intentionally skipped, including explicit requests.
Keep it pinned until Potter explicitly asks to re-enable updates.
EOF
}

list_packages() {
  cat <<'EOF'
althea             latest commit on the default branch
singularcard       latest commit on the default branch
sweetpad           latest stable Nailington SweetPad CLI release; Linux x64 archive
sweetpad-vscode    latest stable Nailington SweetPad extension release; VSIX
codex              latest stable openai/codex release; x86_64 + aarch64 Linux package archives
t3code             latest published nightly; source + pnpm and Cargo dependencies
t3code-wow         latest stable tagged release; addon and bridge installer
auto-rob           latest stable release from Cattn/auto-rob; desktop + headless CLI
google-sans        latest stable release
twitch-drops-miner current x86_64 + aarch64 dev-build ZIPs; refresh both hashes even if version is unchanged
kolf               latest commit on Cattn/kolf multi-proto; flake input lock
nyx-eac            latest commit on chaotic-cx/nyx nyxpkgs-unstable; signed kernel and matching NVIDIA pins
calcite            refresh both Calcite variants, their source locks, and sidecar hashes
calcite-nightly    refresh the pinned/current nightly Calcite source and sidecar hashes
calcite-latest     refresh the latest upstream-main Calcite source and sidecar hashes
EOF
}

# Keep google-sans-flex disabled until Potter explicitly asks to re-enable it.
# Upstream's unrelated tags can select versions with nonexistent font archives.
all_packages=(althea singularcard sweetpad sweetpad-vscode codex t3code t3code-wow auto-rob google-sans twitch-drops-miner kolf nyx-eac calcite)
packages=()
build=false
all=false
skip_custard=false
list_build_targets=false
flake_dir="${NH_FLAKE:-}"

while (($#)); do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --list) list_packages; exit 0 ;;
    --build) build=true; shift ;;
    --skip-custard) skip_custard=true; shift ;;
    --list-build-targets) list_build_targets=true; shift ;;
    --all) all=true; shift ;;
    --flake)
      if (($# < 2)); then
        echo "--flake requires a local directory" >&2
        exit 2
      fi
      flake_dir="$2"
      shift 2
      ;;
    -*) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    *) packages+=("$1"); shift ;;
  esac
done

if "$all" && ((${#packages[@]})); then
  echo "Use either --all or package names." >&2
  exit 2
fi
if ((${#packages[@]} == 0)); then
  packages=("${all_packages[@]}")
fi
# Validate the entire selection before making any changes.
enabled_packages=()
for package in "${packages[@]}"; do
  case "$package" in
    google-sans-flex)
      echo 'Skipping google-sans-flex: intentionally pinned; keep skipped until Potter asks to re-enable it.'
      continue
      ;;
    althea|singularcard|sweetpad|sweetpad-vscode|codex|t3code|t3code-wow|auto-rob|google-sans|twitch-drops-miner|kolf|nyx-eac|calcite|calcite-nightly|calcite-latest) ;;
    *) echo "Unsupported package: $package (see --list)" >&2; exit 2 ;;
  esac
  enabled_packages+=("$package")
done
packages=("${enabled_packages[@]}")
if "$list_build_targets"; then
  for package in "${packages[@]}"; do
    # Nyx EAC is validated with the roundabout system and has no package output.
    [[ "$package" == nyx-eac ]] || printf '%s\n' "$package"
  done
  exit 0
fi
if ((${#packages[@]} == 0)); then
  exit 0
fi

if [[ -z "$flake_dir" ]]; then
  flake_dir="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
fi
cd -- "$flake_dir"
if [[ ! -f flake.nix || ! -d pkgs ]]; then
  echo "Expected this flake's local checkout; use --flake DIR." >&2
  exit 2
fi

# Flush Python's progress output immediately, including when redirected to a log.
# The packaged nix-update tees captured hash-fetching stderr when this is set.
export PYTHONUNBUFFERED=1
export NIX_UPDATE_STREAM_LOGS=1
run_command() {
  printf '[%s] Running:' "$(date +%T)"
  printf ' %q' "$@"
  printf '\n'
  "$@"
}

update_calcite() {
  local source_dir calx_commit calx_release calx_version calx_url calx_hash calx_arm64_url calx_arm64_hash
  local wasmtime_version wasmtime_stem wasmtime_url wasmtime_hash wasmtime_arm64_stem wasmtime_arm64_url wasmtime_arm64_hash
  local source_input

  for source_input in "$@"; do
    nix flake update "$source_input"
  done
  source_input="${!#}"
  source_dir="$(nix eval --impure --raw --expr \
    "(builtins.getFlake (toString $PWD)).inputs.${source_input}.outPath")"
  [[ -f "$source_dir/.github/calx-min-commit" ]] || {
    echo 'Calcite source has no .github/calx-min-commit.' >&2
    return 1
  }
  calx_commit="$(tr -d '[:space:]' < "$source_dir/.github/calx-min-commit")"
  calx_release="$(gh api 'repos/ellipog/calx/releases?per_page=100' --paginate \
    --jq ".[] | select(.target_commitish == \"$calx_commit\") | .tag_name" | sed -n '1p')"
  [[ -n "$calx_release" ]] || {
    echo "No Calx release targets commit $calx_commit." >&2
    return 1
  }
  calx_version="${calx_release#v}"
  calx_url="https://github.com/ellipog/calx/releases/download/${calx_release}/calx-${calx_version}-linux-x64.tar.gz"
  calx_hash="$(nix store prefetch-file --json "$calx_url" | jq -r .hash)"
  calx_arm64_url="https://github.com/ellipog/calx/releases/download/${calx_release}/calx-${calx_version}-linux-arm64.tar.gz"
  calx_arm64_hash="$(nix store prefetch-file --json "$calx_arm64_url" | jq -r .hash)"

  wasmtime_version="$(sed -nE 's/.*WASMTIME_VERSION: str = "([^"]+)".*/\1/p' \
    "$source_dir/src/plugin/wasm_sidecar.calx" | head -n 1)"
  [[ -n "$wasmtime_version" ]] || {
    echo 'Calcite source has no pinned WASMTIME_VERSION.' >&2
    return 1
  }
  wasmtime_stem="wasmtime-v${wasmtime_version}-x86_64-linux-c-api"
  wasmtime_url="https://github.com/bytecodealliance/wasmtime/releases/download/v${wasmtime_version}/${wasmtime_stem}.tar.xz"
  wasmtime_hash="$(nix store prefetch-file --json "$wasmtime_url" | jq -r .hash)"
  wasmtime_arm64_stem="wasmtime-v${wasmtime_version}-aarch64-linux-c-api"
  wasmtime_arm64_url="https://github.com/bytecodealliance/wasmtime/releases/download/v${wasmtime_version}/${wasmtime_arm64_stem}.tar.xz"
  wasmtime_arm64_hash="$(nix store prefetch-file --json "$wasmtime_arm64_url" | jq -r .hash)"

  sed -i -E \
    -e "s|^  calxRelease \? .*|  calxRelease ? \"${calx_release}\",|" \
    -e "s|^  calxHash \? .*|  calxHash ? \"${calx_hash}\",|" \
    -e "s|^  calxArm64Hash \? .*|  calxArm64Hash ? \"${calx_arm64_hash}\",|" \
    -e "s|^  wasmtimeVersion \? .*|  wasmtimeVersion ? \"${wasmtime_version}\",|" \
    -e "s|^  wasmtimeHash \? .*|  wasmtimeHash ? \"${wasmtime_hash}\",|" \
    -e "s|^  wasmtimeArm64Hash \? .*|  wasmtimeArm64Hash ? \"${wasmtime_arm64_hash}\",|" \
    pkgs/calcite/default.nix
}

printf 'Checkout: %s\nPackages: %s\n' "$PWD" "${packages[*]}"
if "$build"; then
  echo 'Mode: refresh pins and hashes, then build applications.'
else
  echo 'Mode: refresh pins and hashes; application builds are disabled.'
fi
echo 'Downloads are saved in the Nix store; cached data may be reused.'
echo 'Hash-fetching logs can include an expected hash mismatch with a "got:" hash.'
echo 'nix-update uses that hash to update the package definition.'
total_started=$SECONDS

# Keep pre-existing edits if an update fails or is interrupted. Back up the
# current file, never git HEAD; each package's changes are kept only on success.
backup_dir="$(mktemp -d)"
active_file=""
active_lock_file=""
cleanup() {
  if [[ -n "$active_file" ]]; then
    cp -p -- "$backup_dir/package.nix" "$active_file"
  fi
  if [[ -n "$active_lock_file" ]]; then
    cp -p -- "$backup_dir/flake.lock" "$active_lock_file"
  fi
  rm -rf -- "$backup_dir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

failed=()
package_index=0
for package in "${packages[@]}"; do
  package_index=$((package_index + 1))
  package_started=$SECONDS
  attr="$package"
  file="pkgs/$package/default.nix"
  args=(--flake --system x86_64-linux)
  case "$package" in
    althea|singularcard)
      args+=(--version=branch)
      downloads='GitHub source archive at the latest default-branch commit'
      ;;
    sweetpad)
      args+=(--use-github-releases --version-regex '^cli-v([0-9]+\.[0-9]+\.[0-9]+-nailington(?:\.[0-9]+)?)$')
      downloads='Linux x64 archive from the latest stable Nailington SweetPad CLI release'
      ;;
    sweetpad-vscode)
      args+=(--use-github-releases --version-regex '^v([0-9]+\.[0-9]+\.[0-9]+-nailington(?:\.[0-9]+)?)$')
      downloads='VSIX from the latest stable Nailington SweetPad extension release'
      ;;
    codex)
      args+=(--use-github-releases --version-regex '^rust-v([0-9]+\.[0-9]+\.[0-9]+)$')
      downloads='x86_64 Linux package archive from the latest stable openai/codex release'
      if ! "$skip_custard"; then
        downloads='x86_64 + aarch64 Linux package archives from the latest stable openai/codex release'
      fi
      ;;
    t3code)
      attr=t3code.unwrapped
      file=overlays/default.nix
      args+=(--version=unstable --version-regex 'v?([0-9].*-nightly\..*)' --use-github-releases)
      downloads='GitHub source archive for the latest published nightly, pnpm packages, and resource monitor Cargo crates'
      ;;
    t3code-wow)
      file=overlays/default.nix
      args+=(--use-github-releases --version-regex '^v([0-9]+\.[0-9]+\.[0-9]+)$')
      downloads='GitHub source archive from the latest stable t3code-wow release'
      ;;
    auto-rob)
      attr=auto-rob.unwrapped
      args+=(--use-github-releases)
      downloads='published desktop + headless CLI ZIP from the latest stable Cattn/auto-rob release'
      ;;
    google-sans)
      downloads='font ZIP from the latest stable GitHub release'
      ;;
    twitch-drops-miner)
      # The tag and URL stay fixed while upstream replaces the ZIP. Always
      # prefetch the original download, rather than checking release versions
      # or trying to hash the extracted AppImage used by the runtime wrapper.
      args+=(--version=skip --no-src --custom-dep zip)
      downloads='current x86_64 dev-build AppImage ZIP; rehash even when the version is unchanged'
      if ! "$skip_custard"; then
        downloads='current x86_64 + aarch64 dev-build AppImage ZIPs; rehash even when the version is unchanged'
      fi
      ;;
    kolf)
      file=flake.lock
      downloads='GitHub source archive from Cattn/kolf multi-proto and its locked flake inputs'
      ;;
    nyx-eac)
      file=flake.lock
      downloads='GitHub source archive and signed kernel and NVIDIA manifests from Chaotic Nyx'
      ;;
    calcite)
      file=pkgs/calcite/default.nix
      downloads='latest source and dependency hashes for both Calcite variants'
      ;;
    calcite-nightly)
      file=pkgs/calcite/default.nix
      downloads='current nightly Calcite source, matching Calx x86_64 + ARM64 releases, and Wasmtime sidecars'
      ;;
    calcite-latest)
      file=pkgs/calcite/default.nix
      downloads='latest upstream-main Calcite source, matching Calx x86_64 + ARM64 releases, and Wasmtime sidecars'
      ;;
  esac
  if [[ "$package" == calcite ]]; then
    update_command=(update_calcite calcite-src calcite-latest-src)
  elif [[ "$package" == calcite-nightly ]]; then
    update_command=(update_calcite calcite-src)
  elif [[ "$package" == calcite-latest ]]; then
    update_command=(update_calcite calcite-latest-src)
  elif [[ "$file" == flake.lock ]]; then
    update_command=(nix flake update "$package")
  else
    args+=(--override-filename "$file")
    if "$build" && [[ "$package" != t3code ]]; then
      args+=(--build)
    fi
    update_command=(nix-update "${args[@]}" "$attr")
  fi

  printf '\n[%s] [%d/%d] Updating %s\n' "$(date +%T)" "$package_index" "${#packages[@]}" "$package"
  printf '  File: %s\n  Downloads when needed: %s\n' "$file" "$downloads"
  cp -p -- "$file" "$backup_dir/package.nix"
  if [[ "$package" == calcite || "$package" == calcite-nightly || "$package" == calcite-latest ]]; then
    cp -p -- flake.lock "$backup_dir/flake.lock"
    active_lock_file=flake.lock
  fi
  active_file="$file"
  package_failed=false
  if run_command "${update_command[@]}" && {
    # The resource monitor shares T3's updated source and has its own fixed-output hash.
    [[ "$package" != t3code ]] ||
      run_command nix-update --flake --system x86_64-linux --version=skip \
        --no-src --override-filename "$file" t3code.resourceMonitor
  } && {
    # Fetch the ARM download too, without requiring an ARM application build.
    [[ "$package" != codex ]] || "$skip_custard" ||
      run_command nix-update --flake --system aarch64-linux --version=skip \
        --override-filename "$file" "$attr"
  } && {
    # Fetch the ARM download too, without requiring an ARM application build.
    [[ "$package" != twitch-drops-miner ]] || "$skip_custard" ||
      run_command nix-update --flake --system aarch64-linux --version=skip \
        --no-src --custom-dep zip --override-filename "$file" "$attr"
  }; then
    if [[ "$package" == kolf ]] && "$build" && ! run_command nix build --no-update-lock-file --no-link --print-build-logs .#kolf; then
      cp -p -- "$backup_dir/package.nix" "$file"
      failed+=("$package")
      package_failed=true
      echo "Failed to build Kolf; restored $file." >&2
    elif [[ "$package" == auto-rob || "$package" == t3code ]] && "$build" &&
      ! run_command nix build --no-update-lock-file --no-link --print-build-logs ".#$package"; then
      # The update target is unwrapped; also verify the public package.
      cp -p -- "$backup_dir/package.nix" "$file"
      failed+=("$package")
      package_failed=true
      echo "Failed to build $package; restored $file." >&2
    elif [[ "$package" == calcite || "$package" == calcite-nightly || "$package" == calcite-latest ]] && "$build"; then
      build_failed=false
      if [[ "$package" == calcite ]]; then
        for target in .#calcite-nightly .#calcite-latest; do
          run_command nix build --no-update-lock-file --no-link --print-build-logs "$target" || build_failed=true
        done
      else
        target=".#$package"
        run_command nix build --no-update-lock-file --no-link --print-build-logs "$target" || build_failed=true
      fi
      if "$build_failed"; then
        cp -p -- "$backup_dir/package.nix" "$file"
        cp -p -- "$backup_dir/flake.lock" flake.lock
        failed+=("$package")
        package_failed=true
        echo "Failed to build $package; restored $file and flake.lock." >&2
      fi
    fi
  else
    cp -p -- "$backup_dir/package.nix" "$file"
    if [[ "$package" == calcite || "$package" == calcite-nightly || "$package" == calcite-latest ]]; then
      cp -p -- "$backup_dir/flake.lock" flake.lock
    fi
    failed+=("$package")
    package_failed=true
    echo "Failed to update $package; restored $file." >&2
  fi
  active_file=""
  active_lock_file=""
  if "$package_failed"; then
    printf '[%s] %s failed after %ds; original file restored.\n' "$(date +%T)" "$package" "$((SECONDS - package_started))" >&2
  else
    if cmp -s -- "$backup_dir/package.nix" "$file"; then
      echo '  No file changes.'
    else
      echo '  Changes made by this update:'
      diff -u --label "before/$file" --label "after/$file" "$backup_dir/package.nix" "$file" || true
    fi
    printf '[%s] Finished %s in %ds.\n' "$(date +%T)" "$package" "$((SECONDS - package_started))"
  fi
done

printf '\nFinished %d package(s) in %ds; %d failed.\n' "${#packages[@]}" "$((SECONDS - total_started))" "${#failed[@]}"
echo "Review changes with: git diff"
if ((${#failed[@]})); then
  printf 'Failed packages: %s\n' "${failed[*]}" >&2
  if [[ -n "${UPDATE_LOCAL_PACKAGES_FAILURE_FILE:-}" ]]; then
    printf '%s\n' "${failed[@]}" > "$UPDATE_LOCAL_PACKAGES_FAILURE_FILE"
  fi
  exit 1
fi
