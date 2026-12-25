# AGENTS.md

Potter's multi-host Nix flake. Git repo: [Nailington/dots](https://github.com/Nailington/dots). The Cursor workspace parent `nixOSmoment/` is an unversioned pile of pre-flake files (`configuration.nix`, old `hyprland.conf`, font drops, `nginx-conf/`). Live config is this directory. Edit here.

Read this file first. Open one topic doc when the task needs it. Start from `main` unless the user says they are on another branch.

For Nix work, read the shared [Nix skill](.agents/skills/nix/SKILL.md). It uses the Agent Skills format for Codex and other agents; agents without skill discovery can read that file directly. Keep `.agents/skills/nix/` as the source of truth.

| Topic | File |
| --- | --- |
| Where code belongs, how to add a host | [docs/agents/layout.md](docs/agents/layout.md) |
| roundabout, abacab, custard, ewbtciast | [docs/agents/hosts.md](docs/agents/hosts.md) |
| agenix, GitHub keys, remote install | [docs/agents/secrets-and-ssh.md](docs/agents/secrets-and-ssh.md) |
| niri / Hyprland / Plasma, KWallet | [docs/agents/desktops.md](docs/agents/desktops.md) |
| Intel iMac, Determinate, Homebrew | [docs/agents/darwin.md](docs/agents/darwin.md) |
| Overlays and local packages | [docs/agents/packages.md](docs/agents/packages.md) |
| KDE Craft sandbox | [docs/agents/kde-craft.md](docs/agents/kde-craft.md) |

## What this flake is for

One flake, many machines, same user (`potter`). A host opts into profiles by import. Shared behavior lives in `modules/`. Anything that is true of only one computer lives in `hosts/<name>/`.

Three host kinds, three constructors in `lib/hosts.nix`:

| Kind | Constructor | Output |
| --- | --- | --- |
| NixOS | `mkNixosHost` | `nixosConfigurations.<name>` |
| macOS | `mkDarwinHost` | `darwinConfigurations.<name>` |
| Nix on Ubuntu/Fedora, no NixOS | `mkHomeConfiguration` | `homeConfigurations."potter@<name>"` |

`osx-kvm` is a macOS *guest* on NixOS (QEMU). It is a Linux home module, not a Darwin host.

## Nixpkgs split

Existing x86_64 Linux hosts track `github:NixOS/nixpkgs/nixos-unstable-small`
(`inputs.nixpkgs`). Keep that choice unless asked to change channels.
`aarch64-linux` uses its own `inputs.nixpkgs-aarch64` on `nixos-unstable`
(explicitly requested for custard), so Pi boot support can advance independently.

Darwin is split because Intel Macs left unstable in 26.11:

- `x86_64-darwin` → `inputs.nixpkgs-darwin` (`nixpkgs-26.05-darwin`) and `nix-darwin` / home-manager `26.05`, until 26.05 EOLs at the end of 2026.
- other Darwin (future Apple Silicon) → `inputs.nixpkgs-unstable`.
- `mkDarwinHost` does this check. Keep new Darwin hosts on that helper.

`overlays.default` (`overlays/default.nix`) is Linux-only and resolves input packages for the target platform. Darwin hosts pass `extraOverlays` only, which defaults to empty.

Inputs that must **not** follow `nixpkgs`:

- `spicetify-nix` — it tracks a Spotify version it can patch.
- `nix-cachyos-kernel` — CachyOS kernel ABI; applied only as `extraOverlays` on roundabout.
- `nixos-raspberrypi` — custard's vendor kernel/firmware retain the upstream nixpkgs pin to match its Cachix builds. Custard's OS and apps still use `nixpkgs-aarch64` on full `nixos-unstable`.
- `determinate` — Darwin only. Never import `determinate.nixosModules` on Linux.

## Where apps go

System profiles stay small: shell, nix, age, fonts, hardware, services. Day-to-day apps go in Home Manager.

- Linux identity: `home/potter` sets `home.username`, `/home/potter`, and `home.stateVersion = "25.11"`. Import it on every Linux potter home.
- Darwin does **not** import `home/potter`. The iMac home is `/Users/potter` and is set in `hosts/ewbtciast/home.nix`.
- `modules/home/common.nix`, `desktop.nix`, `niri`, `hyprland`, `dev-gui.nix`, `gaming.nix`, `creative.nix`, `kde-apps.nix`, `osx-kvm` are Linux. Darwin home imports `zsh.nix` and `ssh.nix` only.
- `modules/nixos/*` is NixOS only. A future HM-only host imports `modules/home/*` and nothing under `modules/nixos/`.

`stateVersion` stays at `"25.11"` on existing hosts. Do not bump it to match nixpkgs.

## How to work

- Do not add test files or test suites to this repository.
- Prefer extending an existing module over a new file. Potter has rejected extra scripts and modules that were not asked for.
- When shelving config (themes, a compositor, a mount), comment the block out. Leave it in the file so it can come back.
- Host-specific imports are commented in the host file with a one-line reason (`# Hyprland + SDDM — enable later / other hosts`). Follow that pattern.
- `lib/hosts.nix` is the checklist for adding a host. Read it before inventing a fourth constructor.
- Commands the user runs are on `PATH` after a switch: `nh`, `sync-age-recipients`, `nixos-remote-install`, `nixos-sd-image`. Do not tell them to `nix run` those scripts. `nh` is not a Nix subcommand. It is the [nix-community/nh](https://github.com/nix-community/nh) package, installed by this flake, wrapping `nixos-rebuild` and `darwin-rebuild` with shorter commands and other quality-of-life features. The binary on `PATH` is `pkgs/nh-wrapped.nix`.
- `nh os switch` / `nh os boot` / `nh os test` / `nh darwin switch` run `sync-age-recipients` first (`pkgs/nh-wrapped.nix`). That hook may commit and push when recipients actually change, and it skips the commit when nothing changed. Do not make a separate git commit for the same secret refresh unless asked.
- Do not commit, push, or re-encrypt secrets unless the user asked, or you are fixing a bug in those scripts. Never print decrypted `secrets/*.age` contents. `secrets/github.age` is a GitHub PAT.
- Public keys in `lib/ssh-keys.nix` and `secrets/recipients.nix` are fine to read. Do not copy password hashes out of host files into chat or docs.

## Permission to build or activate

- **Never start a flake build without the user's explicit permission for that build.** This applies to package and system outputs, local and remote builds, cached outputs, build commands used for validation, and jobs started through a wrapper or automation. Source edits, parsing, and evaluation that cannot trigger a build may proceed within the requested task.
- **Never activate a generation or change the boot default without the user's explicit permission for that action on the named host.** This includes switch, test activation, boot-only changes, rollback, and direct calls such as `switch-to-configuration` or changing the system profile. The rule applies to NixOS, nix-darwin, and Home Manager.
- A command that builds and activates requires explicit authorization for both actions. Build permission covers the build only. Full access, root or sudo access, an available build cache, and a request to edit or set up a configuration grant no deployment authority.

### Remote testing

- Use an isolated checkout for agent-run Nix evaluations, builds, and test activations on another machine. Use a temporary clone under `/tmp` or a separate Git worktree outside `~/dots`, with a detached HEAD or a dedicated test branch.
- Leave the user's remote `~/dots` checkout, branch, index, and existing changes alone. Run fetches, pulls, patch application, and other test setup in the isolated checkout. Point the Nix command at that checkout explicitly and keep any build output links there.
- Follow the build and activation permission rules above when using an isolated checkout.

For an explicitly authorized activation, use the appropriate command from the flake root:

```sh
nh os switch -- --flake .#roundabout      # this laptop
nh os switch -- --flake .#abacab          # headless server
nh darwin switch -- --flake .#ewbtciast   # iMac; run on the Mac
nixos-remote-install --flake .#<host> root@<iso-ip>
```

Building `darwinConfigurations.ewbtciast` needs the iMac (or a Darwin builder). Linux can read the modules; it is not the install path.

## Branches

`main` is the default branch. Work starts there. Potter cuts a branch when a change might be destructive (a big refactor, a new host kind, a sandbox that should not land until it works). Finish or abandon that branch, then return to `main`. Do not treat a side branch as the current config unless the user says they are on it.

Examples of that pattern: `niri`, `macos`, `refactor`, `pre-flake`, and `craft`. What landed from those experiments is already on `main`. The branch itself is the scratch copy.

## Branches of intent that already lost

Recorded so they are not proposed again:

- SSH certificates / a hammerpot.dev CA. Replaced by GitHub `.keys` plus agenix.
- sops-nix. The secret store is agenix.
- A break-glass age identity sitting in the repo.
- Reusing the old `24fire` SSH key. Treat it as untrusted; abacab has its own keypair.
- Putting Plasma and niri on the same host. One greeter stack per host.
