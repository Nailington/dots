# Secrets and SSH

Goal: every flake host can SSH to every other flake host, and every host's key can decrypt the age store, without copying private keys around by hand and without an SSH CA.

Public keys live on GitHub (`Nailington` and `HammerPot`, `lib/github-users.nix`). Managed host private keys are stored encrypted in agenix; a phone’s private key stays in its SSH app unless you explicitly back it up. There is no sops-nix, no SSH CA, and no break-glass key in the repo.

## What is public vs secret

| Path | Contents | Commit? |
| --- | --- | --- |
| `lib/github-users.nix` | GitHub usernames | yes |
| `lib/ssh-keys.nix` | known user **public** keys, login fallback | yes |
| `secrets/recipients.nix` | age recipients: GitHub pubs **plus** host pubs | yes, written by the sync script |
| `secrets/github-login-keys.nix` | GitHub pubs only, for sshd | yes, written by the sync script |
| `secrets/ssh/<host>/*.pub` | snapshot of that host's user and host public keys | yes |
| `secrets/ssh/<host>/*.age` | encrypted private keys | yes (ciphertext) |
| `secrets/github.age` | GitHub PAT (`write:public_key`, plus `repo` if HTTPS push is the fallback) | yes (ciphertext) |
| `secrets/github-automation.age` | repository-authorized GitHub CLI credential for abacab's scheduled update PRs | yes (ciphertext) |
| `secrets/hammerpot-ssh.age`, `secrets/crack-ssh.age` | shared SSH client keys, installed on every NixOS host | yes (ciphertext) |
| `secrets/roundabout-home-proxy.age` | `cliproxy-home` relay secret, used by roundabout and abacab | yes (ciphertext) |
| `secrets/abacab-cache.age` | abacab binary-cache signing key; installed only there | yes (ciphertext) |
| `secrets/abacab-cache.pub` | public cache verification key, trusted by clients | yes |
| `~/.ssh/id_ed25519` on a machine | decrypted user key, installed by agenix | never |

Abacab decrypts `github-automation.age` for its scheduled update
service. systemd passes it as a credential to the service, which uses it for
GitHub PRs and authenticated HTTPS pushes. The token needs contents and pull
request write access for this automation. The SSH-enrollment PAT in `github.age`
does not have the required push access and is kept separate. It is not embedded in Nix expressions,
Git remotes, PR bodies, or committed files.

Host public keys are age recipients so a server can decrypt during activation using `/etc/ssh/ssh_host_ed25519_key`. They are **not** login keys. `sync-age-recipients` keeps them out of `secrets/github-login-keys.nix`. Putting a host key in `authorized_keys` would not help, and the script is written to avoid it.

Anyone can download a `.pub` from GitHub. That does not let them decrypt `.age` files. age encrypts to the public key; only the matching private key decrypts. A new machine can decrypt old secrets only after its public key is added to the recipient set **and** someone who can already decrypt re-encrypts. That re-encrypt is what `sync-age-recipients` does, and it has to run on a machine that already has an identity (today: roundabout).

## Login

`modules/nixos/ssh-github.nix` (imported from `common.nix`):

- `AuthorizedKeysCommand` curls `https://github.com/<user>.keys` for each name in `potter.ssh.githubUsers` (default `lib/github-users.nix`). Failure is non-fatal so a DNS outage does not lock SSH out.
- Static fallback: `lib/ssh-login-keys.nix` (the pubs in `lib/ssh-keys.nix` plus `secrets/github-login-keys.nix`) on both `potter` and `root`.
- Passwords and keyboard-interactive are off.
- If `secrets/ssh/<hostname>/id_ed25519.age` exists, agenix installs it at `/home/potter/.ssh/id_ed25519`.
- Agenix installs the shared `hammerpot` and `crack` client keys on every NixOS host. The existing aliases use `~/.ssh/ssh-key-2024-11-04.key` and `~/.ssh/oracle.key`, respectively. The module pins the SSH host keys for both destinations so the aliases work in batch mode.
- `age.identityPaths` is the host key and the user key.

Darwin cannot use that curl command: nix-darwin already owns `AuthorizedKeysCommand`. `modules/darwin/ssh.nix` installs the same static snapshot, and live GitHub fetch stays NixOS-only. After a new GitHub key appears, `sync-age-recipients` updates the snapshot and a Darwin rebuild picks it up.

## sync-age-recipients

On `PATH`. Also runs automatically at the start of `nh os switch`, `nh os boot`, `nh os test`, and `nh darwin switch`.

From the flake root it:

1. If `hosts/<this-hostname>/` exists, snapshots `/etc/ssh/ssh_host_ed25519_key.pub` into `secrets/ssh/<host>/`. Generates `~/.ssh/id_ed25519` only when the store does not already have `id_ed25519.pub`. An existing snapshot is left alone (no second key, no duplicate GitHub upload).
2. Fetches `https://github.com/<user>.keys` for each user in `lib/github-users.nix`.
3. Updates the login snapshot to GitHub's current keys. Adds newly discovered keys to the age recipient list, keeping all previous recipients.
4. When there are new recipients, re-encrypts every `secrets/**/*.age` with the installer's identity (`~/.ssh/id_ed25519`, else the host key). Login-only changes and unchanged recipients skip re-encryption. Adding a new `.age` file alone does not trigger re-encryption.
5. Commits and pushes **only** when the Git index has changes, after fresh sudo authentication with your account password (`sudo -k -v`, ignoring cached credentials). Default message: `Sync age recipients`. Push uses SSH (`git@github.com:...`) even when `origin` is HTTPS.

An unchanged sync needs no password, so it does not delay the build. When there
are changes to commit, authentication requires an interactive terminal and a
regular user with password-protected sudo access. Failed or cancelled
authentication stops sync (and the invoking `nh` command) before committing or
pushing, leaving changes staged. Sudo only validates authentication; Git still
runs as your regular user. This guards the script's automatic commit/push path;
it does not restrict direct `git push` or replace GitHub access controls.

If this machine cannot decrypt (a new Mac whose key is not a recipient yet), it still commits new `.pub` snapshots and tells you to add `secrets/ssh/<host>/id_ed25519.pub` to GitHub, then run `nh os switch` on roundabout to re-encrypt. Do not invent a second path for that.

Keep unrelated changes **unstaged** before running sync or an `nh` switch: the script's `git commit` includes everything already staged, not just secrets. A failed push leaves the commit locally. Reading this guide or editing these scripts does not run the sync.

`SYNC_AGE_HOST` overrides hostname detection (macOS uses `scutil --get LocalHostName`).

## nixos-remote-install

Wrapper around nixos-anywhere. Name stays `nixos-remote-install`; do not rename the upstream tool. Needs the installer's `~/.ssh/id_ed25519` and a decryptable `secrets/github.age`.

```sh
nixos-remote-install --flake .#<host> root@<iso-ip>
```

`NIXOS_REMOTE_INSTALL_SKIP_SECRETS=1` skips prep and execs nixos-anywhere.

For a host that does not already have both `.age` keys, the script:

1. Generates `potter@<host>` and `<host> host` ed25519 keypairs in a temp dir.
2. POSTs the user pub to `https://api.github.com/user/keys` with the PAT from `secrets/github.age`. HTTP 201 succeeds; a 422 is accepted only after verifying that the same key is already registered on the token's account.
3. Writes the pubs and age-encrypted privates under `secrets/ssh/<host>/`, encrypted to the **installer's** pubkey first.
4. Runs `sync-age-recipients` so the new GitHub key and the new host pub join the recipient set and every `.age` file (including the ones just written) is re-encrypted.
5. Copies the new private keys into nixos-anywhere's `--extra-files` (`/home/potter/.ssh` and the host key) so the machine can decrypt on first boot, then runs nixos-anywhere.

Re-running against a host that already has both `.age` files decrypts and reuses them. It does not mint another GitHub key.

`--prepare-only <private-directory>` performs enrollment and exports the same
private provisioning files without invoking nixos-anywhere, generating hardware
configuration, partitioning, or rebooting. It is used by `nixos-sd-image`.
The destination must not exist and must be outside the checkout/Nix store; keep
the Git index empty. It verifies that the target host identity can decrypt the
age store and that its user key is in the GitHub login snapshot. An untrusted
builder, incomplete encrypted backup, or mismatched keypair is rejected.

## Enrolled SD images

`nixos-sd-image` is on PATH after switching a NixOS host on `common.nix`:

```sh
nixos-sd-image --flake .#custard --output /path/to/custard.img
```

Run on a trusted machine with the existing age identity/GitHub PAT and native
ARM build support or configured QEMU emulation. It calls the enrollment-only
mode above, including its GitHub upload, recipient sync, and commit/push. Repeated
image creation reuses the existing keys and verifies their GitHub registration.

After building the generic image, it copies the image outside the store and
writes the host private/public key into `/etc/ssh/` in its ext4 root partition.
The private file is root-owned mode 0600 and is verified before publishing the
output. This identity must exist before agenix runs during first-boot activation;
agenix then installs the user private key, and tmpfiles supplies its public key.
Only ciphertext and public keys enter the Nix store and Git checkout. No host
key is uploaded to GitHub.

The resulting `.img` contains the host identity and must stay private; it is for
one host, not a public reusable installer. A checksum is emitted alongside it.
The command refuses block devices, existing outputs, and paths inside the flake
or `/nix/store`. It operates on regular files without sudo, loop mounts or a VM.
Optional `--wifi-profile FILE` also provisions the first-boot Wi-Fi file onto
the firmware partition. It does not flash media or run a remote installation.

First-time PAT, if `secrets/github.age` is missing:

```sh
printf '%s' 'ghp_...' | age -e -R ~/.ssh/id_ed25519.pub -o secrets/github.age
```

## Adding a machine to the mesh

1. Host directory + `mkNixosHost` / `mkDarwinHost` (see [layout.md](layout.md)).
2. NixOS: install with `nixos-remote-install`, or create an enrolled image with `nixos-sd-image`, from a trusted builder such as roundabout. Darwin: `nh darwin switch` on the Mac, which snapshots pubs; add the user pub to GitHub; `nh os switch` on roundabout to re-encrypt.
3. Add an SSH client `matchBlocks` entry in `modules/home/ssh.nix` if the alias should exist on every host.

After that, `potter` on any enrolled host logs in with `~/.ssh/id_ed25519`, and sshd accepts every key published on the GitHub accounts in `lib/github-users.nix`.

## Three different things a key can do

An SSH keypair has a public half you can share and a private half you keep on the device.

- **Log in:** sshd checks whether the client's public key is authorized. Termius proves it has the matching private key. GitHub is the public-key directory here.
- **Decrypt:** age encrypts a file to recipient public keys. A matching private key can decrypt it after the file has been encrypted to that recipient.
- **Be backed up:** an `.age` file can contain the private key itself. Publishing the public half on GitHub does not create this backup.

`secrets/github.age` contains the GitHub PAT used to upload new host public keys. It does not contain the keys listed on GitHub or their private halves. Adding a phone key to HammerPot and syncing gives that phone key decryption access to the refreshed store; it does not put the phone's private key in the repo.

`secrets.nix` describes who can decrypt files. The `age.secrets` declarations in host modules describe which files are decrypted and installed during activation. A backup can exist without being installed anywhere.

## Add a phone / Termius key

1. Copy the phone key's **public** half from Termius. Add it to HammerPot's GitHub account as an authentication key, with a recognizable title.
2. Select the matching keypair in Termius and connect as `potter`. A NixOS host using this module checks live GitHub keys at login, provided it can reach GitHub.
3. On roundabout, from the flake root, run:

   ```sh
   nh os switch -- --flake .#roundabout
   ```

   This saves the login fallback and re-encrypts secrets for the new recipient. It may commit and push automatically. Roundabout needs a private key that can already decrypt the store.
4. Update other hosts' checkout and rebuild to install the fresh fallback. On the iMac, run `nh darwin switch -- --flake .#ewbtciast`; Darwin uses the snapshot rather than fetching live GitHub keys.

No phone host directory or SSH module is needed. The SSH service grants the GitHub keys access to `potter` and configures them for `root` on NixOS as well, subject to the server's root-login policy.

## Optional: back up the phone's private key

Export the private key to a protected file **outside the checkout**, such as `~/.ssh/termius-phone`. Do not paste it into Nix, Markdown, chat, or a Git-tracked plaintext file. On roundabout, run from the flake root (requires `age`, `nix`, and `jq`):

```sh
chmod 600 ~/.ssh/termius-phone
mkdir -p secrets/ssh/termius-phone
ssh-keygen -y -f ~/.ssh/termius-phone > secrets/ssh/termius-phone/id_ed25519.pub
nix eval --json --file secrets/recipients.nix \
  | jq -r '.[]' > /tmp/termius-age-recipients
age -e -R /tmp/termius-age-recipients \
  -o secrets/ssh/termius-phone/id_ed25519.age ~/.ssh/termius-phone
age -d -i ~/.ssh/id_ed25519 secrets/ssh/termius-phone/id_ed25519.age >/dev/null
```

The temporary recipient file contains public keys only. Successful verification exits without printing the private key. Encrypt to the full current recipient list immediately: sync only re-encrypts when it finds new recipients.

Commit only the encrypted private key and its public `.pub` file. Sync automatically discovers every `secrets/**/*.age` file. The existing directory-based rules in `secrets.nix` already cover `secrets/ssh/termius-phone/id_ed25519.age`, so no extra declaration is needed. No `age.secrets` module entry is needed for a backup either.

Everyone with a private key matching a store recipient can recover this backup.

Recover to a new file outside the repo:

```sh
(umask 077; age -d -i ~/.ssh/id_ed25519 \
  -o ~/.ssh/termius-phone-restored secrets/ssh/termius-phone/id_ed25519.age)
```

## Remove a key / lost phone

The login snapshot follows GitHub, but **age recipients are append-only**. Removing a key from GitHub removes it from the live login feed; run sync and rebuild hosts to update their static snapshots too. Also check `lib/ssh-keys.nix`, whose explicit fallback keys remain authorized independently of GitHub.

For decryption access, removing a key from GitHub alone is insufficient. A deliberate revocation requires removing its public key from `secrets/recipients.nix` and re-encrypting every secret to the remaining recipients using a trusted identity. The current sync script does not automate revocation. Remove the key from every fetched/fallback source too, or sync can add it again.

Re-encryption cannot take away access to older ciphertext in Git history or copies someone already saved. If a private key was compromised, rotate affected secrets (including the PAT and backed-up private keys) as needed.
