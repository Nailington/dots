# custard: Raspberry Pi 5 migration

Captured on 2026-10-29 from this Raspberry Pi 5 Model B Rev 1.0, aarch64,
4 GB RAM, running EndeavourOS with a Raspberry Pi 6.18 kernel. The current
microSD is `/dev/mmcblk0` (about 461 GiB); `/dev/sda` is the separate Samsung
T7 NTFS data disk (about 932 GiB). Device names must be checked again at install.

## Configuration and support

`nixosConfigurations.custard` uses the existing `mkNixosHost` helper, integrated
Home Manager, agenix, GitHub SSH login, and native `aarch64-linux` packages.
Its dedicated `nixpkgs-aarch64` input is **nixos-unstable**, not `-small`.
Existing x86_64 and Darwin input revisions are unchanged. Linux package/tool
outputs now exist for both architectures; ARM does not export the local
x86-only application binaries.

The pinned [nixos-raspberrypi](https://github.com/nvmd/nixos-raspberrypi) input
supplies the Pi 5 base, HDMI/VC4, Bluetooth and SD-image modules. Its vendor
kernel and matched boot/wireless firmware retain that project's own nixpkgs
pin so their derivations can match its Cachix builds. Do not make that input's
nixpkgs follow ours. Custard's OS and applications remain on our separate full
ARM `nixos-unstable`; Pi media overlays are not applied globally.

Boot is directly from Raspberry Pi firmware into Linux using the upstream
`kernel` bootloader. It maintains separate generation directories under
`/boot/firmware/nixos/` instead of using U-Boot/extlinux. Older generations can
be selected through `os_prefix` in `config.txt`; this is not an interactive
U-Boot boot menu. Use microSD for this installation. The disk labels, first-boot
Wi-Fi import and private SSH enrollment are unchanged.

`flake.lock` pins `nixos-raspberrypi/develop`, which selects the kernel and boot
firmware. Upstream's Cachix serves specific store paths, so check cache
availability after moving that pin. The kernel version's `unstable_<date>` suffix
identifies the Pi kernel source snapshot, independently of the OS/application
channel.

The cached kernel package predates unstable's `kernel.target`/`buildDTBs`
metadata defaults. A host-local passthru extension supplies that metadata
without changing its build or output paths. The complete device-tree directory,
including firmware overlays, is enabled.
The upstream board utility and udev/tmpfiles rules are supplied from its own
package outputs because our unstable pin no longer exports those attributes.
The generic all-hardware profile and unused ZFS support are disabled for this
ext4 Pi image.

Niri, DMS, the DMS greeter, Mesa, and Xwayland are available for ARM. The
[pinned DMS flake](https://github.com/AvengeMedia/DankMaterialShell/blob/8ce37501bd9c4dcbac04d1deb4e57d50f3e2c94f/flake.nix)
explicitly includes `aarch64-linux`. The same niri bindings, DMS fragments,
Kitty configuration, KWallet, GTK setup, and KDE apps are reused from roundabout.
Monitor modes are host-specific: `hosts/custard/outputs.kdl` sets custard's HDMI
mode, separately from roundabout's outputs. Qtengine is built against the host's
Qt/KDE versions, avoiding plugins from the older x86 input pin.

This establishes configuration/package support, not a successful boot test.
The first boot after reflashing the current card must test HDMI, Wi-Fi,
Bluetooth, audio, acceleration, DMS login/lock, file-manager mounts, screenshots,
and the apps you use. Keep the T7 backup available during this migration.
With 4 GB RAM, start with a single 1080p display and assess
responsiveness. Zram and a 64 GiB swapfile are enabled. Local Nix builds are off
(`max-jobs = 0`): derivations absent from binary caches build on abacab, which
must be reachable over Tailscale.

If niri starts to a black screen, check its
[ARM/render-device guidance](https://niri-wm.github.io/niri/Getting-Started.html)
and `/dev/dri/` before adding a `render-drm-device` override. No device number is
hardcoded here. The shared window rules are reused. Hardware video decode
and Minecraft/modpack performance still need testing on the real desktop.

## Application manifest

- [apps.tsv](apps.tsv): app/tool mapping, pinned ARM metadata, existing flake
  overlap, migration decision, and exceptions. A supported metadata entry means
  nixpkgs declares support; it is not a claim that the package was built or run.
- [pacman-explicit.txt](pacman-explicit.txt): every explicitly installed pacman
  package with its version, including fonts, drivers, and old desktop components.
- [pacman-foreign.txt](pacman-foreign.txt): all foreign/AUR packages with versions,
  including dependencies such as Electron runtimes.
- [desktop-launchers.tsv](desktop-launchers.tsv): installed visible application
  launchers and their package owners, including dependency-installed GUI tools.

All visible launcher owners are accounted for in the mapping, including the
EndeavourOS-specific welcome/update utilities that are not carried to NixOS.

The Flatpak CLI was not installed. `~/.local/bin` also contains standalone Codex
and T3 launchers; the flake supplies those through the shared dev-tui profile.
This is a package/launcher inventory, not an audit of arbitrary scripts, browser
extensions, npm/pip environments, or every downloaded application in the home.

The carried app base follows roundabout: Firefox, Google Chrome (with KWallet),
Equibop, GitHub Desktop, Cursor, DiscordChatExporter, Dolphin, Ark,
Inkscape, Prism Launcher, Twitch Drops Miner, Kitty, mpv, qBittorrent, SingularCard, Flameshot,
and familiar CLI/development tools. Meld and the partition tools remain available.
The shared common, KDE, dev-tui and NixOS desktop modules already cover many of
these. Like roundabout, custard selects app profiles from `modules/home`:
`arm/desktop.nix`, `arm/dev-gui.nix`, `arm/creative.nix`, and `arm/gaming.nix`.
The ARM profiles own the package selections and desktop defaults;
`hosts/custard/home.nix` contains imports and host-specific settings. Keep these
profiles aligned with roundabout for the same tasks, using native ARM packages
where available. Chromium, Vesktop, and Xed are shelved in favor of Chrome,
Equibop, and Cursor. The lighter selection omits extra VM GUIs, benchmarks, duplicate
Discord clients, Steam/Wine, CUDA OBS, and the larger creative/emulator set.
Slack, Zoom, Cider, Quickgui, and the local SweetPad/sim-relay binaries remain
excluded because these pinned packages do not support ARM Linux.
BlueBubbles is disabled on custard at Potter's request.

App defaults follow roundabout: Dolphin for files/removable volumes, Ark for
archives, Kitty for terminals, btop for monitoring, and DMS for audio/network
controls. Thunar and its extensions, Xarchiver, Xfce Terminal, WezTerm, Glances,
Pavucontrol, and the NetworkManager applet/editor remain commented out in
`arm/desktop.nix`. KDE Partition Manager and the re-enabled GParted are both
retained for partition editing. The rsync CLI is
kept instead of Grsync, and iperf3 instead of iperf2 (their protocols differ).
Wget, rsync, SSHFS, and Qt5 Breeze are supplied by the system package set.
The ARM desktop also selects the same appearance packages as roundabout:
GTK 3/4, adw-gtk3, Qt5/Qt6 Breeze, Breeze GTK/icons, Qt5ct/Qt6ct, Nwg-look,
and Lxappearance. Both use the same Posy cursor, shared DMS GTK setup, and
qtengine Breeze style with DMS-generated colors; GTK/Qt themes are not pinned
separately in Home Manager. The original EndeavourOS
inventory is retained; `apps.tsv` records the reduced migration selection.

Exceptions:

- AnyDesk has an ARM nixpkgs package, but the vendor
  [requires Xorg for incoming sessions](https://support.anydesk.com/anydesk-for-linux-raspberry-pi).
  It is not enabled. Incoming AnyDesk control of the niri session will not work
  as a supported workflow. SSH/Tailscale remain available.
- The installed `chrome-remote-desktop-existing-session` AUR workflow has no
  direct package here and depends on the old desktop/session setup. It is not
  carried. A replacement remote desktop workflow needs a separate decision.
- JDownloader has no `jdownloader` attribute in this pinned nixpkgs. Keep its data
  for a later packaging/runtime choice; no unverified installer is added.
- Neofetch was removed upstream; Fastfetch is already in the common profile.
- i3, Picom, Polybar, Dunst, LightDM/SDDM, and the old lockers are replaced by
  niri/DMS/greetd. Rofi themes stay available in the repo but DMS is the launcher.
- The dozens of explicitly installed Nerd Font families are preserved in the
  raw inventory, not all installed again. The shared font set supplies Roboto
  Mono Nerd Font, Google Sans/Code/Flex, and emoji/fonts used by this desktop.
- JDK 21 is the shared default. Preserve Prism instance data and verify the Java
  version/native libraries needed by each instance rather than restoring Arch
  JDK paths. Dependency-owned JDK 17 and the rolling JDK are listed for review.

## Replace the current microSD installation

Do not run `nh os switch` on EndeavourOS to convert the current installation.
The intended install reuses the current microSD and erases EndeavourOS and all
data on that card. The T7 holds the verified full-home backup; it must remain
outside all formatting. Preserve the latest flake checkout and the first-boot
Wi-Fi file there too, since both changed after the full-home backup. Back up
any required data outside home separately before writing installation media.
The NTFS T7 can hold archive
files, but a plain copy to NTFS does not preserve all Unix metadata; use a
metadata-preserving archive or a filesystem that supports it. Keep private keys
and application tokens out of this repository and the Nix store.

Create the enrolled image on a trusted builder such as roundabout (or abacab
if its identity can decrypt the existing age store). Switch that machine's
updated host configuration first so `nixos-sd-image` is on PATH and ARM emulation
and the Pi Cachix cache are enabled. This is needed even if ARM emulation was
already enabled before the cache migration. On roundabout, use
`nh os switch -- --flake .#roundabout` from the updated checkout. Then, with
unrelated changes unstaged:

```sh
nixos-sd-image --flake .#custard --output /path/to/custard.img
```

The command reuses the enrollment flow from `nixos-remote-install`: it creates
or reuses custard's SSH identities, uploads only the user public key to GitHub,
backs up both private keys as `.age` files under `secrets/ssh/custard/`, and runs
recipient sync. This step commits/pushes enrollment changes just like remote
installation. The builder needs its existing SSH identity and the decryptable
GitHub PAT in `secrets/github.age`; the PAT is not included in the image as
plaintext. An unrelated staged change is refused before enrollment.

Before building, the command verifies that custard's host identity can decrypt
the age store. It then builds the SD image and provisions a writable copy
outside the checkout/Nix store. That copy contains the private SSH host key in
its ext4 root filesystem **before first-boot activation**. Agenix uses it to
install Potter's encrypted user key; tmpfiles restores the public-key snapshot.
No private key is added to a derivation or checked into Git as plaintext.
Existing identities are reused; incomplete backups or mismatched keys fail
rather than silently rotating the host's identity.

The shared system profile trusts `https://nixos-raspberrypi.cachix.org` with
the upstream signing key on custard, roundabout and abacab. Retain the Pi
input's locked package set to use its kernel/firmware cache. Other uncached ARM
applications still build under QEMU. Abandoning the older kernel build does
not discard other successfully built packages; Nix reuses matching store paths.

The output is an uncompressed `custard.img` plus `custard.img.sha256`. Choose an
unused output filename; the command will not overwrite existing files or write
to a block device. No sudo, loop mounts, or VM is needed to provision the image.
Allow working space for the image and a temporary copy of its root partition.
The image contains custard's private host identity: keep it private and flash
it only onto custard. The raw `system.build.sdImage` derivation remains available
for build diagnostics, but direct `nix build` alone does **not** enroll or seed keys.

Save the actual provisioned `.img` and its checksum to the T7 before erasing
the running card. A result symlink or the unprovisioned Nix-store image is not a
substitute. Verify the checksum after copying. Keep the current flake archive
and any optional Wi-Fi profile there as well.

For the image route, shut down the Pi, move this same card to another computer
with a card reader, and flash the image there. Verify the destination: writing
an image erases that card. Do not write an image over the Pi's mounted root
disk. A second microSD is not required. If the card must stay in the Pi, the
alternative is a Pi-compatible installer running entirely in RAM; that
bootstrap is not currently implemented or tested by this flake.

Roundabout and abacab enable
`boot.binfmt.emulatedSystems = [ "aarch64-linux" ]` in their host files. After
switching the updated configuration on the chosen builder, either x86_64 host
can build custard through QEMU user-mode emulation. Use the latest checkout.
Their own system/package platform stays x86_64.

For automatic Wi-Fi before login, supply `--wifi-profile /private/path/custard-wifi.nmconnection`
to the image command, or copy it onto the flashed card as described below.
With a local display/input devices, it is also fine to log in and join Wi-Fi
manually through DMS; Ethernet and Wi-Fi pre-provisioning are optional.
The image sets Potter's initial desktop/sudo password
from `initialHashedPassword` in the host configuration. The password was supplied
privately and hashed locally; its plaintext is not in the flake. Log into DMS
as `potter` with that password after first boot.

From an existing trusted host such as roundabout, a GitHub-authorized SSH
identity can also connect as root to administer the system or reset the password:

```sh
ssh root@<custard-lan-ip>
passwd potter
```

The initial password applies when the account is first created. It can be
changed later with `passwd`; rebuilds preserve subsequent password changes.
Root SSH uses keys; Potter's wheel sudo asks for the local password. The known
public-key snapshot permits SSH login
without having an agenix private-key backup on custard yet. Mounts use the
`CUSTARD`/`CUSTARD_FW` labels so a flashed card can switch to the regular host
configuration later. The SD image expands root on first boot. Do not leave two
cards with the same labels attached during that boot.

Restore user data deliberately. Home Manager owns the declared shell/Kitty/niri
files and uses `.backup` for existing files; do not replace its managed links
with a wholesale Arch `/etc` or home-config restore. The USB T7 remains outside
all formatting and mounts at `/run/media/potter/T7` by UUID `5D9E678510127802`.
The optional NTFS-3G mount preserves the current `uid=1000,gid=1000,umask=0002`
rules and `nosuid,nodev,relatime`, with `nofail` and 10-second device/mount
timeouts so a missing or failed disk does not prevent boot.

Images created with `nixos-sd-image` are already enrolled in the
[SSH/agenix process](../agents/secrets-and-ssh.md). Restore the checkout containing
the enrollment commit on custard before its first rebuild. There is no separate
post-install GitHub upload, private-key backup, or recipient bootstrap step.
The creation command performs those actions when run; editing or evaluating the
flake does not enroll a real host.

After the host is installed and the checkout is in place, its usual command is:

```sh
nh os switch -- --flake .#custard
```

That wrapper runs recipient sync and may commit/push when keys change; keep
unrelated work unstaged. Tailscale needs authentication/state migration before
its old identity is usable. Once authenticated, Tailscale advertises custard as
an exit node on startup. T3 binds to `100.71.39.67:3773`, with the shared
Tailscale startup guard waiting for that address before starting the service.

## First-boot Wi-Fi

Custard can connect to Wi-Fi before anyone logs in. Its NetworkManager startup
wants `custard-wifi-bootstrap.service`, which runs first and imports an optional
`/boot/firmware/custard-wifi.nmconnection`. The service installs it as a
root-owned, mode-0600 profile under `/etc/NetworkManager/system-connections/`,
flushes that filesystem, then removes the copy from the firmware partition.
Subsequent boots use the saved profile. Without an import file, the service is
skipped and NetworkManager starts normally. NetworkManager's keyfile permissions
and format are documented [upstream](https://networkmanager.dev/docs/api/latest/nm-settings-keyfile.html).

On 2026-10-31, the running Pi's active WPA-PSK connection was used to prepare:

```text
/home/potter/.local/share/custard/first-boot/custard-wifi.nmconnection
```

This private file includes the current network's credentials, unrestricted
system autoconnect, and automatic IPv4/IPv6 configuration. It is not tied to an
interface name or a desktop login. It was validated with libnm and offline
nmcli without modifying the current connection. The file is outside Git and
the Nix store; no password is embedded in the flake or its SD-image output.
If the router credentials change, prepare an updated connection file before
installing. This file was created after the full-home backup.

The same-card migration snapshot on the T7 is
`extra_backup/custard-install-<timestamp>/custard-install.tar`. It contains
`dots/` (including Git metadata and uncommitted changes) and the separate
`custard-wifi.nmconnection`. The archive preserves Unix permissions that the T7
cannot enforce directly. It is not encrypted and contains the Wi-Fi password;
keep it private alongside the full-home backup.

After flashing, mount the **reflashed card's `CUSTARD_FW` FAT partition** on the
other computer. Extract the connection file to a private temporary directory
on that computer and copy it to the firmware partition's root. Replace the
source/destination mounts below with their actual paths; the destination is
not the T7 partition:

```sh
wifi_stage="$(mktemp -d)"
tar --extract \
  --file=/path/to/T7/extra_backup/custard-install-<timestamp>/custard-install.tar \
  --directory="$wifi_stage" custard-wifi.nmconnection
sudo install -m 0600 "$wifi_stage/custard-wifi.nmconnection" \
  /path/to/CUSTARD_FW/custard-wifi.nmconnection
sync
rm "$wifi_stage/custard-wifi.nmconnection"
rmdir "$wifi_stage"
```

Unmount the card from the other computer and boot it in the Pi. Custard should join the same
Wi-Fi network without Ethernet or a password prompt. Find its address through
the router's DHCP client list, then use the optional root SSH access above. Its
address may differ from EndeavourOS's address. Keep the provisioning file
private: it contains the Wi-Fi password. Reflashing requires copying it again.

This provisions the installed custard system. A future RAM-based remote
installer must also be given Wi-Fi support and credentials; adding this hook
alone does not configure that separate installer environment.

## Optional remote reinstall

`hosts/custard/disk.nix` describes a destructive GPT layout on `/dev/mmcblk0`:
1 GiB FAT firmware and the remaining space as ext4 root. It intentionally
excludes the T7. The SD-image module owns the root/firmware mounts; the host
defines the optional T7 mount. Disko uses the same root/firmware labels and only
supplies formatting/mount scripts.

The repo's `nixos-remote-install` wrapper can prepare SSH/agenix keys and run
nixos-anywhere, but **its default generic kexec installer is not a verified Pi 5
boot path**. Do not point the default command at this running EndeavourOS
system. A remote reinstall needs a Pi-compatible installer running from RAM or
other safe media, a suitable ARM build host, and a deliberate no-generic-kexec
installation plan. Do not format the mounted root card of a normal SD installer.
The wrapper also normally regenerates `hardware-configuration.nix`. For a Pi
reinstall, direct hardware generation to a separate file and review it: do not
overwrite the hand-maintained SD-image/firmware definitions in this host. The
image route above avoids those bootstrap assumptions, including when reusing
the current microSD after shutting the Pi down.
