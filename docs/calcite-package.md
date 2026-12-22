# Calcite package

`pkgs/calcite/default.nix` builds [Calcite](https://github.com/ellipog/calcite)
(Minecraft server in Calx). Nothing is enabled on any host; the package is only
exposed as `.#calcite-nightly`, `.#calcite-latest` (upstream), and
`.#calcite-fork` (Nailington). `.#calcite` remains an alias for the nightly
package for compatibility.

## Pick a source

Sources are non-flake inputs: `calcite-src` and `calcite-latest-src`
(ellipog/calcite), plus `calcite-fork-src` (Nailington/calcite). The updater
advances both upstream inputs to the latest `main`; the fork is pinned to
`local/ports-rebased-2` @ `2df5e86` (edit the `rev=` in its `flake.nix` URL, or override).
`modules/home/dev-tui.nix` installs `calcite-fork`; swap it to `calcite-latest`
for the latest upstream source or `calcite-nightly` for the current nightly pin.

| Want | One command |
| --- | --- |
| Current nightly | `nix build .#calcite-nightly` |
| Latest upstream main | `nix build .#calcite-latest` |
| Fork as locked | `nix build .#calcite-fork` |
| Refresh both upstream variants | `update-local-packages calcite` |
| Refresh nightly only | `update-local-packages calcite-nightly` |
| Refresh latest only | `update-local-packages calcite-latest` |
| A fork branch | `nix build .#calcite-fork --override-input calcite-fork-src 'github:Nailington/calcite?ref=plugin-ports-preview'` |
| A commit | `nix build .#calcite-fork --override-input calcite-fork-src 'github:Nailington/calcite/<sha>'` |
| Upstream tag/commit | `nix build .#calcite-latest --override-input calcite-latest-src 'github:ellipog/calcite/<sha>'` |

`--override-input` leaves `flake.lock` alone. Add `nix flake lock --override-input ...`
instead to persist it. Branch names containing `/` need `?ref=`. A branch that
only exists locally (e.g. `local/ports-rebased`) must be pushed first, or use
`git+file:///path/to/calcite?ref=local/ports-rebased` as the override.

Without flake inputs (needs a hash; build once with the default fake hash and copy
the real one from the error):

```nix
pkgs.calcite.fromGitHub { owner = "Nailington"; rev = "some-branch-or-sha"; hash = "sha256-..."; }
# or: pkgs.calcite.override { src = pkgs.fetchFromGitHub { ... }; }
```

## Pins that move with upstream

- Calx release: Calcite's `.github/calx-min-commit` names the Calx commit; its
  matching release tag goes in `calxRelease` and `calxHash` (arguments of
  `pkgs/calcite/default.nix`, overridable with `.override`). Hash:
  `nix store prefetch-file --json https://github.com/ellipog/calx/releases/download/<tag>/calx-<tag-without-v>-linux-x64.tar.gz | jq -r .hash`
- Wasmtime: `wasmtimeVersion` / `wasmtimeHash` follow `WASMTIME_VERSION` in
  `src/plugin/wasm_sidecar.calx` (the package selects the x86_64 or aarch64
  Wasmtime C API asset for the target system).

## How it is built and linked

- Builds with `calx build --release --verbose src/calcite.calx -o calcite` using nixpkgs'
  wrapped clang and lld (CI also uses the system clang; the release archive ships
  no toolchain). The wrapper supplies glibc headers and `Scrt1.o`/`crti.o`, which
  the bundled toolchain lacks on NixOS.
- The Calx release binary needs only libc/libm; `autoPatchelf` fixes its interpreter.
- Runtime libraries were found by grep: `runtime/calx_http.c` in Calx `dlopen`s
  `libcurl.so.4`; `src/plugin/wasm_sidecar.calx` loads `libwasmtime.so` from the
  executable's directory or `$CALCITE_WASMTIME`. The wrapper sets `LD_LIBRARY_PATH`
  (curl, openssl, zlib, libstdc++), `CALCITE_WASMTIME`, `SSL_CERT_FILE` and
  `CURL_CA_BUNDLE`. nix-ld is not required.
- Outputs: `bin/calcite` (wrapper), `libexec/calcite` (real binary),
  `libexec/libwasmtime.so` (unmodified upstream bytes).

## First build and checks (not yet run)

```sh
nix build .#calcite-latest -L
nix shell nixpkgs#binutils -c readelf -d result/libexec/calcite | grep -E 'NEEDED|RUNPATH'
ldd result/libexec/calcite
result/bin/calcite --help   # then run against a scratch dir on a spare port, offline
```

## Using it on abacab (not enabled)

```nix
# hosts/abacab/default.nix
# environment.systemPackages = [ pkgs.calcite-latest ];  # or pkgs.calcite-fork
```

The live server keeps using `~/aut/start.sh` until you switch it. Firewall ports
are untouched.
