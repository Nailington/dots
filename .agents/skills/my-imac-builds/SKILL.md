---
name: my-imac-builds
description: The user's personal Apple build setup. This Linux machine builds iOS and macOS apps on their M1 iMac (potter@georges-imac) through SweetPad over SSH, signs with their paid team ZNZ64553FT (AppleDeveloper@hammerpot.dev), uses dev.hammerpot.* bundle IDs, and installs on their iPhone 14 Pro or the iMac's simulators. Use whenever the user asks to build, run, test, install, archive, or "push to my phone", starts a new app, picks a bundle ID, mentions the iMac, their iPhone, or signing, or when an Xcode project needs compiling from this machine.
---

# Building on the user's iMac

This machine runs Linux and has no Xcode. Every Apple build runs on the user's iMac over SSH, driven by the `sweetpad` CLI on this side. SweetPad copies the project to the iMac, builds it there, and installs it on the target. You don't need ssh, rsync, xcodebuild, simctl or devicectl for this.

Run every command from the project root, or pass `-C <dir>`. Add `-o json --non-interactive` so a command never waits on a prompt.

This skill holds the user's machine-specific facts. For SweetPad itself, load the `sweetpad` skill (`/sweetpad`) for general CLI usage and `sweetpad-remote` (`/sweetpad-remote`) for how remote sync, sessions and results work. Run `sweetpad <command> --help` before guessing a flag.

## The machines

### The iMac

| | |
|---|---|
| SweetPad name | `M1 iMac` (saved with `sweetpad remote add`) |
| SSH target | `potter@georges-imac` |
| Network | Tailscale. `georges-imac` is a MagicDNS name, currently `100.96.247.64` |
| Auth | SSH key. Runs use `BatchMode=yes`, so a password or host-key prompt fails the command |
| Xcode | 26.0.1 at `/Applications/Xcode-26.0.1.app` (Swift 6.2) |
| Synced projects | `~/.sweetpad/remote/<hash>/` on the iMac |
| DerivedData | `~/Library/Developer/Xcode/DerivedData/` on the iMac |

If a command can't reach the iMac, run `tailscale status | grep georges-imac` on this machine. "offline" means the iMac is asleep or off Tailscale. Ask the user to wake it. Don't change SSH or Tailscale settings yourself.

### The user's iPhone

| | |
|---|---|
| Model | iPhone 14 Pro |
| UDID | `00008120-001A11D8343B401E` |
| Name | `Potter’s iPhone` (SweetPad may print it with a stray `?`, so match on the UDID) |
| iOS | 27.0.1 |
| Developer Mode | On |
| How it connects | Paired with the iMac. It connects over Wi-Fi (`transport: localNetwork`), so it has to be on the same network as the iMac, or plugged into it by USB |

The phone is not connected to this Linux machine. Everything reaches it through the iMac.

### Simulators on the iMac

| Simulator | UDID |
|---|---|
| iPhone 17 Pro (iOS 26.0, usually booted) | `FE19104D-2829-417E-905F-270A37973990` |
| iPhone 16 | `A81E5A77-3216-4A52-BC73-A8268C537CFA` |
| iPhone 16 Pro | `CA6DACDB-AFBA-4DB6-8432-A34DAD5A8F03` |
| iPad (A16) | `1ACA7447-1E58-4EEA-B3F7-03445B74CEF6` |

For the current list, run `sweetpad devices --remote "M1 iMac" -o json --non-interactive`.

### Apple developer account

The Apple ID is `AppleDeveloper@hammerpot.dev` (George Shaw IV), and it's the one signed into Xcode on the iMac. Xcode knows two teams:

| Team | ID | Type | Use |
|---|---|---|---|
| George Shaw IV | `ZNZ64553FT` | Paid Individual membership | Always use this one. It's the team the user ships with. Projects set `DEVELOPMENT_TEAM = ZNZ64553FT` |
| George Shaw (Personal Team) | `BT2ZA8S87T` | Free | Don't use it. Its profiles expire after 7 days and it lacks capabilities like App Groups |

The iMac's keychain holds an Apple Development certificate and an `Apple Distribution: George Shaw IV (ZNZ64553FT)` certificate.

Expect `ZNZ64553FT` in every project. Projects usually set it in a shared xcconfig (for example `Config/Shared.xcconfig`) or in the target's build settings. If a project names a different team, or none, ask the user before you change it. To check which teams Xcode on the iMac is signed into (read-only):

```bash
ssh -o BatchMode=yes potter@georges-imac 'defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier'
```

### Bundle IDs and domains

The user owns `hammerpot.dev`. Build every identifier from it in reverse DNS order:

| Identifier | Pattern | Example for an app named "Trail Notes" |
|---|---|---|
| App | `dev.hammerpot.<appname>` | `dev.hammerpot.trailnotes` |
| Extension | `<app bundle ID>.<extension>` | `dev.hammerpot.trailnotes.widget` |
| App Group | `group.<app bundle ID>.shared` | `group.dev.hammerpot.trailnotes.shared` |

Use a lowercase app name with no hyphens. When a project has an xcconfig, keep the prefix in one variable, such as `BUNDLE_ID_PREFIX`, and derive the extension and App Group IDs from it. Existing projects may already do this, so check their xcconfig files before adding a new variable.

The user also owns `nailington.net`. Don't use it for apps unless the user explicitly asks.

## Commands

Find the scheme first:

```bash
sweetpad scheme list --remote "M1 iMac" -o json --non-interactive
```

Install and launch on the iPhone ("push to my phone"):

```bash
sweetpad device info 00008120-001A11D8343B401E --remote "M1 iMac" --timeout 20 -o json --non-interactive
sweetpad run --remote "M1 iMac" --scheme <Scheme> --on 00008120-001A11D8343B401E --detach -o json --non-interactive
```

Run `device info` first. When it returns `"ready": false` and `"locked": true`, or the reason says it "did not connect", the phone is asleep or locked. Ask the user to unlock it and keep it on Wi-Fi, then try again. A finished run can return `"pid": null`. That still means the install worked. Tell the user that if the app didn't open by itself, they should tap it.

Run on the simulator:

```bash
sweetpad run --remote "M1 iMac" --scheme <Scheme> --on FE19104D-2829-417E-905F-270A37973990 --detach -o json --non-interactive
```

Compile only (no install):

```bash
sweetpad build --remote "M1 iMac" --scheme <Scheme> --on <UDID> -o json --non-interactive
```

Errors and warnings from the last build. This command rejects `--scheme` and `--on`:

```bash
sweetpad build diagnostics --remote "M1 iMac" -o json --non-interactive
sweetpad build logs --remote "M1 iMac"        # full log, including signing output
```

Tests:

```bash
sweetpad test --remote "M1 iMac" --scheme <Scheme> --on FE19104D-2829-417E-905F-270A37973990 -o json --non-interactive
```

Archive and export an .ipa:

```bash
sweetpad archive --remote "M1 iMac" --scheme <Scheme> --export-method debugging -o json --non-interactive
```

Checking the iMac's toolchain:

```bash
sweetpad doctor --remote "M1 iMac" -o json --non-interactive
```

Two `doctor` warnings are expected: missing `pymobiledevice3`, which only streams device logs, and missing `swiftlint`. Neither one blocks a build.

## Things to know

- SweetPad syncs uncommitted and untracked files. A build includes whatever is in the working tree, including other people's work in progress. Run `git status` first, and tell the user if the build will contain changes you didn't make.
- A run with `--detach` installs and launches, then returns. Without it, the command keeps streaming logs and won't exit on its own.
- Physical devices don't support hot reload (`--hot`) or debugger attach over this link. Use them on the simulator.
- To see or tap the simulator's screen, use the T3 device tools (`device_list`, `device_open`, `device_screenshot`). Don't use simctl over ssh.

## Swift skills to use while building

Building and pushing an app is only part of the job. Load whichever of these the work calls for:

| Area | Skills |
|---|---|
| SwiftUI views and design | `swiftui-design-principles`, `swiftui-pro`, `swiftui-ui-patterns`, `swiftui-view-refactor`, `swiftui-performance-audit`, `frontend-design`, `figma-to-swiftui` |
| Interface text | `writing-for-interfaces`, `deslop` |
| Accessibility | `swift-accessibility-skill` (use with any UI work), `ios-accessibility`, `swiftui-accessibility-auditor`, `uikit-accessibility-auditor`, `appkit-accessibility-auditor`, `swift-focusengine-pro` |
| Architecture and API design | `swift-architecture-skill`, `swift-api-design-guidelines-skill`, `swift-format-style` |
| Concurrency | `swift-concurrency`, `swift-concurrency-expert`, `swift-concurrency-pro` |
| Persistence | `swiftdata-expert-skill`, `swiftdata-pro`, `swiftdata-testing`, `core-data-expert` |
| Testing | `swift-testing`, `swift-testing-expert`, `swift-testing-pro` |
| System features | `app-intents`, `widgets`, `background-execution`, `observability`, `swift-security-expert` |
| Review | `ios-code-audit`, `appstore-review` |
| App Store Connect and TestFlight | the `asc-*` skills, starting with `asc-cli-usage`, `asc-signing-setup`, `asc-xcode-build` and `asc-testflight-orchestration` |

`ios-simulator-skill` expects Xcode on the local machine. From here, drive simulators with SweetPad and the T3 device tools instead.

## When signing fails

Device installs and archives need code signing, which uses the Apple ID signed into Xcode on the iMac. If Xcode has no account, or the account's session has expired, the build fails with errors such as:

- `No Account for Team "..."`
- `No signing certificate "iOS Development" found`
- `No profiles for '<bundle id>' were found`
- `Signing for "<target>" requires a development team`
- `Your session has expired. Please log in.`
- `No Account for Team "ZNZ64553FT"` in particular means the paid account dropped out of Xcode

Don't work around these by switching to the free Personal Team or changing the project's signing settings or bundle IDs. Stop and tell the user:

> The build on the iMac failed because Xcode there has no valid Apple account for signing. On the iMac, open Xcode > Settings > Accounts, sign in with AppleDeveloper@hammerpot.dev (team ZNZ64553FT), or sign in again if it shows an expired session. Then tell me to try again.

Once the user has signed in, a missing or outdated provisioning profile can usually be fixed by letting Xcode refresh it:

```bash
sweetpad run --remote "M1 iMac" --scheme <Scheme> --on 00008120-001A11D8343B401E --detach -o json --non-interactive -- -allowProvisioningUpdates
```

An `errSecInternalComponent` error, or a message that the keychain is locked, means the iMac's login keychain is locked in the SSH session. The Apple account itself is fine. Ask the user to log in at the iMac, or to unlock the keychain there. Don't run `security unlock-keychain`, and don't change keychain access yourself.

Simulator builds don't need signing. If the simulator builds but the phone fails with one of the errors above, the problem is the account, not the code.
