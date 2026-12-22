# Packages and overlays

`overlays.default` in `flake.nix` is Linux-only and resolves packages for the target
platform. Darwin hosts do not use it. See [darwin.md](darwin.md).

## Local packages (`pkgs/*/default.nix`)

Each is `callPackage`'d in the overlay.

| Attr | What it is |
| --- | --- |
| `rofi-themes-collection` | Nailington's rofi theme fork (`inputs.rofi-themes`, `flake = false`) |
| `posys-cursor-scalable` | Posy's hyprcursor theme |
| `seguiemj`, `hojas-de-plata`, `google-sans`, `google-sans-flex` | fonts, also listed in `modules/nixos/common.nix` |
| `althea`, `singularcard` | Potter's apps |
| `cider` | Cider music client (packaged; the extracted AppImage under the workspace parent is leftover) |
| `twitch-drops-miner` | x86_64 + aarch64 AppImage wrapper, exposed under both Linux `packages` outputs; copies itself to a writable dir because the app writes next to its binary |
| `auto-rob` | Cattn/auto-rob releases: standalone headless CLI + Electron GUI in an FHS env. Installed on both NixOS hosts by `modules/home/common.nix`. Abacab's cron uses the packaged CLI with the desktop app's default workspace |
| `kde-craft` | FHS sandbox. See [kde-craft.md](kde-craft.md) |
| `sweetpad`, `sweetpad-vscode` | Nailington's remote Mac fork: Linux CLI archive and editor VSIX from separate GitHub releases |
| `codex` | Official `openai/codex` Linux package archive (`x86_64` + `aarch64`), including `codex-code-mode-host`, `codex-exec-server`, bundled `rg`/`bwrap`, and voice runtime |

The x86 `nix-index` overlay uses the upstream flake and supplies `pkg-config`
and `libzstd` for its Rust build. The updater validates it alongside the local
packages in both update scopes, including runs where there are no new pins.
Custard uses `nix-index` from its own nixpkgs pin.

`discordchatexporter-cli` and `discordchatexporter-desktop` use the
`Nailington/DiscordChatExporter` fork, pinned together in `flake.nix`.
Their NuGet dependency manifests are under `pkgs/discordchatexporter/`;
regenerate both with each package's `fetch-deps` when changing the source pin.
The desktop override keeps settings in `$XDG_CONFIG_HOME/discordchatexporter`
(defaulting to `~/.config/discordchatexporter`), as in the original Nix package.

## Updating local GitHub packages

`update-local-packages` is installed on NixOS by `modules/nixos/common.nix`.
It wraps [nix-update](https://github.com/Mic92/nix-update), editing the local
package definitions and recalculating source and dependency hashes. Run from
this checkout, or supply `--flake /path/to/newFlake` (`NH_FLAKE` also works):

```sh
update-local-packages --list
update-local-packages sweetpad althea    # selected packages
update-local-packages twitch-drops-miner # rehash both mutable dev-build ZIPs
update-local-packages --all             # all supported packages
update-local-packages --build sweetpad sweetpad-vscode # update and build both release packages
git diff
nh os switch -- --flake .#roundabout
```

For the first switch while the new script is still untracked, use
`nh os switch -- --flake path:.#roundabout` so Nix includes it.

The package installs Zsh completion for flags, package names (with their update
policies), and directories after `--flake`. Open a new terminal after switching.
Package suggestions come from `--list`, exclude packages already selected, and
are suppressed after `--all`. Completion only lists choices; it runs no updates.

Althea and SingularCard follow their default branches. The two SweetPad
packages track the fork's stable `cli-v…-nailington` and `v…-nailington` release
tags respectively, including numbered respins.
Codex tracks the latest stable `rust-v…` release from `openai/codex` (skipping
prereleases) and refreshes both the x86_64 and aarch64 Linux package archives
(`--skip-custard` skips the aarch64 hash).
T3 Code stays on published nightlies and refreshes its source, pnpm, and Cargo hashes.
T3 Code for World of Warcraft follows stable tagged releases.
Auto-rob follows stable releases from `Cattn/auto-rob`; Google Sans also follows
stable GitHub releases. **Keep Google Sans Flex updates disabled until Potter
explicitly asks to re-enable them.** Its upstream tags can select versions with
nonexistent font ZIPs (for example, `v97.000`). The updater omits it from default
and `--all` selections and completion, and explicitly requesting
`google-sans-flex` prints a skip message without changing its pin or hash.
Twitch Drops Miner rehashes its `dev-build` ZIPs even when the version stays
the same. By default it refreshes both the x86_64 and aarch64 ZIPs.
`--skip-custard` refreshes the x86_64 ZIP and includes the same set of
packages. The package exposes the original download as `zip` for nix-update's
`--custom-dep` handling. `--build` also verifies the x86_64 wrapper.

Kolf uses the upstream flake on `Cattn/kolf`'s `multi-proto` branch, retaining
its tested nixpkgs pin. It replaces the stock Kolf in the KDE apps profile on
roundabout and custard and is exposed as `packages.<linux-system>.kolf`.
`update-local-packages kolf` runs `nix flake update kolf`; `--build` also builds
the x86_64 package. A failed update or build restores the previous lockfile.

`update-local-packages nyx-eac` refreshes the Nyx input. Roundabout reads the
matching NVIDIA pin from Nyx's manifest and uses Nyx's signed kernel modules.
The roundabout system checks cover this input.

Calcite has nightly and latest-main source inputs plus architecture-specific
fixed-output downloads for the Calx compiler and the Wasmtime Linux sidecar.
`update-local-packages calcite` advances both upstream inputs, reads
`.github/calx-min-commit` and the pinned Wasmtime version, finds the matching
Calx release, prefetches both x86_64 and aarch64 assets, and updates their
hashes in `pkgs/calcite/default.nix`. The split
commands `calcite-nightly` and `calcite-latest` refresh one input each. None
build Calcite unless `--build` is supplied. If upstream has not published a
Calx release for the required commit, the update fails and restores both
`flake.lock` and the package file.

The supported targets and policies are in `scripts/update-local-packages.sh`.
Expose new package build targets under `packages.x86_64-linux` before adding
them there.

This command updates `flake.lock` only for Kolf; it does not commit, push, or
apply the system. Use `nix flake update` separately for other inputs such as
rofi-themes. It restores a package's file to its pre-run contents if that update
fails (including existing uncommitted edits), continues with the other packages,
and exits nonzero if any failed. Without `--build`, fetching dependency hashes
does not prove the app builds; upstream changes can still need packaging fixes.

Output is verbose by default: each package prints its position in the run,
expected downloads, commands, live hash-fetching logs, elapsed time, and its
file changes. The packaged nix-update has a small local patch to stream stderr
while retaining it for hash parsing; Python output is unbuffered. A hash mismatch
with a `got:` value is expected during hash discovery. The updater uses that
value to replace the old hash; the final package status reports success/failure.

The same patch handles Nix's lazy source trees: if `nix flake metadata` reports
a source path that is not on disk yet, nix-update runs `nix flake prefetch`
before evaluating it. This materializes the tracked checkout and lets evaluation
fetch the inputs needed by the selected package.

Source-based packages download GitHub repository archives; T3 also fetches
pnpm packages. SweetPad downloads the published CLI tarball and VSIX, Auto-rob
downloads the published application ZIP, and the Google Sans packages download
font ZIPs. These go into the Nix store. Nix may also fetch or build tools required
by the fetchers; application builds require `--build`.

Release-only binaries cannot track source commits: Auto-rob needs a newly
published ZIP. The updater currently excludes Posy's multi-archive cursor
theme, DAMX's coupled packages, and Cider's non-GitHub download. Local font files
are also unchanged.

## Auto-rob on NixOS

`auto-rob` follows upstream's CLI-first launcher: no arguments run one portfolio
job; `auto-rob --gui` opens the desktop app (also used by the desktop entry).
The CLI uses Nix's Node 22 directly, without Electron, a display, or an FHS
sandbox. The GUI retains the FHS wrapper. Both are installed by the shared
Linux Home Manager profile on roundabout and abacab.

```sh
auto-rob --help
auto-rob --version
auto-rob --check             # checks setup without starting a portfolio job
auto-rob list codex --json
auto-rob --gui
```

The default workspace is `~/.config/auto-rob/workspace` (respecting
`XDG_CONFIG_HOME`); `AUTO_ROB_WORKSPACE` selects another directory. Headless
runs require an existing strategy prompt and an authenticated Cursor or Codex
CLI with Robinhood connected. The package does not create or migrate account
state. Abacab's cron jobs invoke the packaged CLI without a workspace override,
using the existing strategy, notes, and configuration in
`~/.config/auto-rob/workspace`. The CLI includes its Node runtime.

Use `update-local-packages auto-rob` to refresh the released ZIP and hash, or
`update-local-packages --build auto-rob` to also build the CLI and GUI wrappers.

## SweetPad on NixOS

`pkgs/sweetpad/default.nix` and `pkgs/sweetpad-vscode/default.nix` pin separate
GitHub release assets from Nailington/sweetpad. Nix installs the published
x86_64 Linux CLI and unpacks the published VSIX without compiling either app.
`modules/home/dev-gui.nix` installs the CLI and uses Home Manager's `programs.cursor`
to link the fork extension and CodeLLDB. The linked fork keeps the previous
`sweetpad.sweetpad` identity so Cursor can reuse saved workspace state. The
registry-regeneration marker stays disabled: Home Manager's default hook deletes Cursor's
`extensions.json`, and Cursor then loses the existing installed-extension list.
Keep that hook disabled. Cursor's extensions remain mutable; existing settings
are merged with an absolute `sweetpad.remote.cliPath` and stay writable.
No config migration or manual extension install is needed on the managed laptop.

```sh
nh os switch -- --flake .#roundabout
```

Reload Cursor after switching. Disable auto-update for **SweetPad** in its
extension menu so a Marketplace update cannot replace the remote fork. Keep the
Mac unselected until its setup is ready. This setup does not target `ewbtciast`.

The x86_64 Linux flake outputs are `sweetpad` and `sweetpad-vscode`. The latter
also includes the original `share/vsix/sweetpad.vsix` for manual installs in
other editors. The original VSIX uses `nailington.sweetpad-nailington`; don't
install it alongside the Home Manager copy in Cursor.

When the other Mac is ready, install the matching fork CLI release there,
enable Remote Login, configure Xcode/signing, and check that a noninteractive
SSH session can find its CLI. Then, from the laptop:

```sh
sweetpad remote add "iMac" <ssh-alias-or-user@host>
sweetpad doctor --remote "iMac"
sweetpad devices --remote "iMac"
```

Choose **SweetPad: Select Remote Mac** in the project's Cursor window. Simulator
streaming additionally needs an Apple Silicon Mac with Node/npm. SSH config,
private keys, the remote registry, and Mac provisioning are not managed by this
package.

## Antigravity CLI and ACP

`dev-tui.nix` installs both `antigravity-cli` and `antigravity-acp`. The overlay
makes `agy_acp_server` (and its `.par` alias) launch `agy acp` from the same pinned
CLI, so their runtime versions stay aligned. Google's older standalone ACP ZIP
uses a separate release series and cannot be updated using the CLI's versioned URL.

T3 Code 0.1.10 and newer launches `agy acp` directly and recommends CLI 1.5.12
or newer. In T3's Antigravity provider settings, set the custom executable to
`/etc/profiles/per-user/potter/bin/agy` to select the Nix-managed runtime over
an older T3-managed installation. T3 adds the `acp` argument itself.

## T3 Code nightly

On both NixOS hosts, `t3code-install.service` runs as potter after Home Manager
and the lingering user manager are ready: `t3 service install`, then
`t3 service restart`. It runs at boot and again when the home generation or T3
package changes. Installing a new version needs network access to download T3's
standalone runtime. Installation retries up to six times, 15 seconds apart, to
allow DNS/connectivity to recover if a switch restarts NetworkManager. A
persistent failure still fails the unit. The base user unit stays writable and
owned by T3.
Each host's `home.nix` supplies `~/.config/systemd/user/t3code.service.d/host.conf`,
binding port 3773 to that host's Tailscale IPv4 address. Update that drop-in if
the machine is re-enrolled with a different Tailscale address.
The shared `dev-tui.nix` profile adds a `tailscale.conf` user-unit drop-in:
`tailscale wait` blocks every server start until Tailscale is running and its
interface has an IP, then `tailscale ip --assert` checks the configured bind
address. Startup has no timeout, so slow network startup does not exhaust T3's
restart limit while Tailscale is still connecting.
The installer explicitly sets `T3CODE_HOME=/home/potter/.t3`, and both user-unit
drop-ins pin `T3CODE_HOME=%h/.t3`, keeping service state in the existing server
home even when the desktop uses a separate directory.

The `t3code` overlay in `flake.nix` builds a pinned published nightly using
nixpkgs' source package. Home Manager's `t3code` entry installs it.
Build it separately with `nix build .#t3code`.

To update, run `update-local-packages t3code`. It refreshes the version, source
revision and hash, `pnpmDeps` hash, and the resource monitor's Cargo hash together
in the overlay. Pass `--build` to verify the wrapped package, including the
resource monitor.

The desktop launcher sets `T3CODE_HOME=$HOME/.t3-desktop` and `T3CODE_PORT=3774`,
overriding inherited values. The background service sets `T3CODE_HOME=%h/.t3`
and `T3CODE_PORT=3773`, so Desktop can start first while the service waits for
Tailscale.
The CLI and service keep `~/.t3`, including all existing threads;
do not copy or symlink the live database into the desktop directory.
After switching, open the desktop app, run `t3 pair` in a terminal, and paste
the fresh pairing URL into **Settings → Connections → Add environment**.
Select that environment to continue existing threads. Pair once per desktop
profile; saved connections survive restarts. To use the desktop only as a client,
turn off **Local environment** in **Settings → Connections** after pairing.
Keep pairing URLs private.

Abacab's NGINX serves each T3 environment by hostname on its Tailscale address.
After deploying abacab, add `100.120.61.10` as a restricted nameserver for
`t3.hammerpot.dev` in the Tailscale admin console under **DNS → Nameservers**.
The boot-started dnsmasq answers on TCP and UDP port 53 at that address.

| Environment | HTTPS address | T3 listener |
| --- | --- | --- |
| abacab | `https://abacab.t3.hammerpot.dev` | `100.120.61.10:3773` |
| roundabout background service | `https://roundabout-cli.t3.hammerpot.dev` | `100.67.7.114:3773` |
| roundabout desktop | `https://roundabout-gui.t3.hammerpot.dev` | `100.67.7.114:3774` |
| custard | `https://custard.t3.hammerpot.dev` | `100.71.39.67:3773` |
| Crack | `https://crack.t3.hammerpot.dev` | `100.87.123.57:3774` |
| Flying | `https://flying.t3.hammerpot.dev` | `100.106.203.73:3773` |
| George’s iMac | `https://geo-imac.t3.hammerpot.dev` | `100.96.247.64:3773` |
| hammerpot-server | `https://hammerpot.t3.hammerpot.dev` | `100.109.191.111:3773` |

`https://t3.hammerpot.dev` lists these environments, their reachability from
abacab, and a button to create a one-time pairing code valid for five minutes.
**Create link command** generates a fresh code and a copyable
`t3 environment link <url> --pairing-code <code> --access full-access`
command. Use the access dropdown to change that setting before copying.
Run the command on the other machine to let its agents work on the selected
environment. Enable **Labs → Linked environments** on both machines. Append
`--base-dir <directory>` if the other machine uses a custom T3 data directory.
This creates a link from the other machine to the selected environment; create
the reverse direction separately if needed.
**Peer links** shows outgoing links from each environment and the status its T3
CLI reports. Remote link checks use the same SSH access as pairing. An empty
link list and an unreadable link list appear separately. Reload either view for
an update. Status checks are shared for 15 seconds.

To issue and renew the directory's HTTPS certificate, add a public DNS-only
`A` record for `t3.hammerpot.dev` pointing at `45.92.216.66`. Public HTTP serves
only `/.well-known/acme-challenge/` for the directory hostname, and its public
HTTPS listener rejects the handshake. The restricted nameserver resolves the
directory to `100.120.61.10`, where its private HTTPS listener serves the page.

Open the directory from a device owned by abacab's Tailscale account. Clicking
**Create pairing code** runs T3 on abacab for its own environment and uses
abacab's existing `potter` SSH configuration for the others. The destination
must already be trusted for batch SSH and have a working T3 executable.
Check both from abacab with `ssh -o BatchMode=yes -o StrictHostKeyChecking=yes
<ssh-target> t3 --version`. For Hammerpot, use `/home/ubuntu/.local/bin/t3`.
For Crack, use `/home/ubuntu/.t3-potter/bin/t3` with the data directory
`/home/ubuntu/.t3-potter` when issuing a code. Codes are generated on
request. Use the pairing link for a client or paste the displayed code into
**Linked environments** with the target URL.

Each upstream is the T3 server on that machine. For an existing background
service on Flying, set `T3CODE_HOST=100.106.203.73` and `T3CODE_PORT=3773` in its
`service.env` and run `t3 service restart`. For a foreground server, pass
`--host 100.106.203.73 --port 3773` to `t3 serve` using that environment's data
directory. Allow TCP 3773 from abacab's Tailscale address (`100.120.61.10`) in
the Windows firewall if it blocks the connection. Add other machines in
`t3Backends` in `hosts/abacab/nginx.nix` once abacab can reach their T3 listener.
A machine used only as a desktop or mobile client needs Tailscale access to
abacab and can pair directly from the app.

On the target environment, run `t3 auth pairing create --ttl 5m --base-url
<https-address>` using its address above. In the desktop app, paste the printed
pairing URL into **Connections → Add environment**. On mobile, enter the HTTPS
address and printed token in **Add environment**. Each hostname also supports
its own browser session.
Use a pairing code from the roundabout desktop app's **Sharing & access**
settings for `roundabout-gui.t3.hammerpot.dev`.

Enable **Labs → Linked environments** on both environments for a two-way link.
In the app, connect to both over their HTTPS addresses with permission to manage
access, then select **Link back** when creating the link. You can also create
each direction separately with the target environment's HTTPS address and a
fresh pairing code. A connection saved as `localhost` is local to that machine.

Keep the public DNS-only wildcard `*.t3.hammerpot.dev` pointed at `45.92.216.66`.
Public port 80 serves `/.well-known/acme-challenge/` for individual NixOS ACME
certificates and returns 404 for other HTTP paths on these hostnames. Public
TLS handshakes for the configured T3 hostnames are rejected. The T3 proxy is
served only on `100.120.61.10:443`. Use `journalctl -u
acme-order-renew-roundabout-cli.t3.hammerpot.dev` to check issuance.

From a tailnet client, check the split DNS answer with `dig
roundabout-cli.t3.hammerpot.dev` and verify T3 with `curl --fail
https://roundabout-cli.t3.hammerpot.dev/.well-known/t3/environment`. Existing
clients and peer links can continue using the `.ts.net` ports 8443–8449 while
they migrate to the new URLs.

Both launchers retain the C++ runtime in `LD_LIBRARY_PATH` because Linux
`node-pty` prebuilds lack a runtime search path. Remove those runtime additions once
nixpkgs#569702 reaches the pinned input; keep the nightly pin and desktop home default.

## T3 Code for World of Warcraft

`modules/home/gaming.nix` supplies Node.js and grim for the upstream
`ryanrhughes/t3code-wow` installer, and adds `~/.local/bin` to the shell PATH.
Zsh also adds it on each shell start so terminals opened from an existing
desktop session pick it up without logging out.
The flake pins the bridge and addon to a tagged GitHub release. On roundabout,
`t3code-wow-install.service` runs that release's upstream installer as potter
after the T3 Code service setup. It records the release after success and skips
reinstalling it on subsequent boots and switches.

```sh
update-local-packages t3code-wow
nh os switch -- --flake .#roundabout
t3code-wow status --log
```

The installer keeps the bridge and addon writable under
`~/.local/share/t3code-wow` and reuses the existing game path and scoped T3
session. It owns the base user service. Home Manager's
`t3code-wow.service.d/nix.conf` drop-in selects the current generation's Node
and capture tools. The bridge uses the existing T3 server home (`~/.t3`).

On niri, upstream's generic grim backend reads the strip at desktop coordinates
`0,0`; keep WoW fullscreen on the display at that origin, with its top-left
corner unobscured. It does not track a moved/windowed game as its Hyprland backend
does. After an update, use `/reload` in game; new addon folders require a full
game restart. Dictation needs a separately configured backend.

Keep Steam's performance monitor and other overlays away from the top-left
corner too. Steam's monitor can cover the strip's header: the addon still
receives thread lists and reports connected, but thread contents stay loading
and outgoing commands queue. `t3code-wow status` then shows `decoded: 0` and no
addon check-in even though capture itself succeeds. Move the monitor under
Steam Settings → In Game → Overlay Performance Monitor, then run `/t3 selftest`;
its round-trip check must pass, not just the bridge/T3 connection checks.

## Temporary upstream fixes

These live in `overlays.default` and should be deleted once nixpkgs has them. Each has a comment with the reason:

- `helium` — from `inputs.helium` (`github:Nytelife26/nixpkgs/helium/init`) until the nixpkgs PR lands. Uses `legacyPackages`, so it cannot move onto Darwin as written.
- `khal` — pass `sphinxBuilders` as `"html man"`: the current Sphinx hook reads only the first element of a structured Bash array, otherwise skipping manual-page generation and failing with a missing `man` output. Remove when the hook handles arrays correctly.
- `openldap` — `doCheck` off on i686 only (koffydrop / nixpkgs#426717) so x86_64 still uses the cached build.
- `azahar` — add `#include <cstring>` after glibc 2.42 (azahar-emu/azahar#2232).
- `aseprite` — `fmt/core.h` → `fmt/format.h` when the quoted include is still present (fmt 12). The substitute is conditional so a later nixpkgs bump does not fail the build.
- `vmware-workstation` — wrap the GUI in system-library mode with current C GTK/font libraries, retaining VMware's bundled C++ GTK interfaces because their ABI differs from current gtkmm. Its GTK 3.14 cannot render DMS's modern adw-gtk3 theme, and its GLib/fontconfig cannot load current dconf/font configuration. Supply matching GTK schemas, the SVG-capable pixbuf loader cache, MIME data, and fallback icons; otherwise opening the file picker can abort with "No GSettings schemas are installed". Keep the GUI on X11 so the DMS XSettings bridge supplies live settings; do not force a theme name. Restore `unpacked/vmware-tools-windows/windows.iso` in the underlying package's `lib/vmware/isoimages` too: nixpkgs currently omits that component, and VMware's install menu resolves it through the underlying package's `libdir`. Use the locally pinned patchelf 0.15.2 for this package: both 0.18 and 0.19.2 move `vmnet-natd`'s `.dynamic` section into a read-only LOAD segment, causing a startup segfault when the linker writes `DT_DEBUG` and failing `vmware-networks.service` during switches. Remove that patcher override when the default handles this binary correctly; `vmnet-natd -h` must print usage (exit 124), not segfault. Services and VMX still use the upstream binaries.

Codex's overlay backports [nixpkgs 16b463698a5b](https://github.com/NixOS/nixpkgs/commit/16b463698a5b9f20881b6c5f1150ce37e2456db9) for version 0.167.0, adding AWS-LC, Oniguruma, SQLite, and Zstd to its build inputs. The pinned Rust hooks require system libraries; without AWS-LC, Codex 0.167.0 fails during `aws-lc-sys` discovery. Older pins, including custard's 0.166.0, predate those hooks and are left unchanged to avoid unnecessary ARM rebuilds. Remove this override once the fix reaches the locked nixpkgs inputs.

When a rebuild fails in one of these packages, check whether nixpkgs already fixed it before adding another patch.

Roundabout's kernel package extension in `hosts/roundabout/default.nix` runs
`kmodigest` on VMware's installed modules after stripping. The local Linuwu Sense
package does the same. Their custom installers bypass `modules_install` and omit
the `.ko.cer` files required by the current module aggregator. Remove the VMware
extension when its upstream package generates those certificates itself.

## Caches

The Linux clients and iMac also trust abacab's private cache at
`http://100.120.61.10:5000`, reachable over Tailscale. Its public signing key is
`secrets/abacab-cache.pub`; the private key is agenix-encrypted in
`secrets/abacab-cache.age` and installed only on abacab. Abacab does not add itself
as a substituter. Darwin settings use `determinateNix.customSettings`; Linux uses
`nix.settings`. Linux builds cannot produce Darwin packages, but the cache can
serve signed Darwin results copied into abacab's store.

Harmonia serves existing store outputs, with Zstd transport compression when
the client supports it. A miss never starts a build. Abacab's
daily timer runs `nix-cache-scheduled`, which starts `nix-flake-update` when due
and then `nix-cache-build` after a successful update. The updater refreshes inputs
and local packages once per local Sunday-to-Saturday week in a separate checkout,
evaluates all host outputs, builds the supported local x86_64 packages, and
publishes a branch/PR. It merges updates that pass on the first attempt.
After a successful update, remaining daily runs skip updates and build `main`.
Manual `nix-cache-update` runs updates regardless of the weekly marker and
starts a cache build after a successful update, including a run with no pin
changes. It starts triage on failure or immediately checks an existing triage
PR for a repair, using that PR's original scope. Pass `--no-triage` to skip T3
for that invocation and close any new failed update PR. It can be combined
with `--skip-custard` in either order. An existing triage PR stays open.
`nix-cache-build` builds `main` without running updates.
Both commands accept `--skip-custard`. The scoped updater refreshes all supported
local packages and shared flake inputs. It skips custard's dedicated
`nixpkgs-aarch64` and `nixos-raspberrypi` pins and the ARM Twitch Drops Miner
download. The scoped cache build prebuilds the full roundabout and abacab
system closures. The default build targets are roundabout and custard.
An update, evaluation, or package build failure opens a PR for manual review.
The description names failed packages and target systems, lists evaluated NixOS
hosts that depend on the failing output, includes failing `.drv` paths when Nix
reports them, and gives the run log path on abacab. The updater starts a GPT‑6.2
Sol thread with high reasoning in abacab's T3 Code `dots` project. Its worktree
starts at the failed commit, with a failure summary and excerpts from the logs.

Every five minutes, `nix-flake-update-triage.service` checks for a completed repair
from that worktree or a commit pushed to the PR. It can publish the repair as a
fast-forward to the existing PR branch. It evaluates and builds the new PR head
using the original run's scope. It checks the local packages and prebuilds the
full NixOS closures for abacab, roundabout, and custard. A `--skip-custard` run
prebuilds abacab and roundabout. The PR comment reports package and system build
results separately, with the exact commit and log path. If a repaired commit
fails, the updater opens a new T3 thread at that commit with the latest failure
logs. It repeats the repair and validation cycle for as many commits as needed.
Timer runs reuse the same thread while the failed commit stays unchanged. You
can also push a fix to the PR at any point.

Review and merge or close the PR yourself. Abacab retains each host's latest
validated triage closure after manual merge so it can serve the built
dependencies during a switch. A validated full-scope update counts for the week
once you merge it. `nix-cache-logs` includes the triage service. Abacab records
the first T3 thread ID alongside the original run log, and subsequent thread IDs
under `attempts/<commit>` in that run directory.

An open update PR still blocks fresh weekly updates and the separate `main`
cache build. Failures in that cache build open an issue tagging both accounts.
Successful updates and merge errors do not send review notifications.
The build service builds the selected Linux system closures from the
exact GitHub `main` revision, reusing upstream caches and retaining three successful
builds per host. See [hosts.md](hosts.md) for commands and retention paths. Only
custard also offloads cache misses to abacab; other clients build misses locally.
The new ciphertext and public key must be included when sharing these changes;
Git flakes omit untracked files.

`modules/nixos/common.nix` trusts:

- `https://cache.lantian.pub/lantian` (Lantian, used by the CachyOS kernel path)
- `https://hyprland.cachix.org`
- `https://nixos-raspberrypi.cachix.org` (custard's vendor kernel/firmware;
  enabled on roundabout and abacab too so image builds can substitute them)

Custard takes its kernel and boot/wireless firmware directly from the locked
`nixos-raspberrypi` input's package outputs. That input keeps its own nixpkgs
pin for cache matching; ordinary custard packages still come from our full
ARM `nixos-unstable` input. Avoid overriding the vendor kernel configuration or
making its nixpkgs follow ours: either changes the derivation and can lose the
cached build. A published cache does not guarantee every revision/output is
present. Verify the exact kernel output before promising a download.

The host's narrow overlay also supplies `raspberrypi-utils` and
`raspberrypi-udev-rules` from the Pi input. Its board modules reference both
through `pkgs`; the latter is used by udev and systemd tmpfiles. Our unstable
pin no longer exports these attributes. Keep these vendor dependencies together.

`niri-flake.cache.enable` is false on purpose.

## nix-ld

`programs.nix-ld.enable` is in `modules/nixos/common.nix`, so abacab gets it too. That is the intended place for "this host runs unpacked binaries," not a one-off package.

## Hardware packages that look like they should be one module

They are split because they are different projects:

- `modules/nixos/linuwu-sense/` — Linuwu-Sense kernel module (`package.nix` + module).
- `modules/nixos/damx/` — DAMX daemon and GUI.
- `modules/nixos/acer-sense/` — `acer-ctl.sh` for the DAMX plugin. It does not belong inside linuwu.

roundabout enables all three. Another host should import only the ones that match its hardware.
