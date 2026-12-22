{
  lib,
  stdenv,
  fetchurl,
  fetchFromGitHub,
  autoPatchelfHook,
  makeWrapper,
  llvmPackages,
  curl,
  openssl,
  zlib,
  cacert,
  # Calcite source. The flake passes inputs.calcite-src (or calcite-fork-src).
  # Standalone: calcite.override { src = fetchFromGitHub { ... }; } or passthru.fromGitHub.
  src,
  # Must match Calcite's .github/calx-min-commit. Bump with its hash when upstream does:
  #   nix store prefetch-file --json <asset url> | jq -r .hash
  calxRelease ? "v0.1.0-nightly.202612220620",
  calxHash ? "sha256-qqjJNyqmXQo2spv7o3jOPolXmnpHZ/klgrsSDX8LYuA=",
  calxArm64Hash ? "sha256-9LGtUzaL5DuJjs909ULyX6iW5+ZUUF0pEp4shlQM4n4=",
  # Pinned in Calcite's src/plugin/wasm_sidecar.calx and tools/wasmtime_sidecar.calx.
  wasmtimeVersion ? "48.0.11",
  wasmtimeHash ? "sha256-4ZxDbfOSal5wEP0lQOIebW1uRUIni7ToozLIAghEuLY=",
  wasmtimeArm64Hash ? "sha256-OBMdo4JEpjc4HphKVCMnLwBJqJwBU8/V4Tzu4FfQF7Q=",
}:

let
  calxVersion = lib.removePrefix "v" calxRelease;
  target = stdenv.hostPlatform.system;
  calxTarget =
    if target == "x86_64-linux" then "linux-x64"
    else if target == "aarch64-linux" then "linux-arm64"
    else throw "calcite: unsupported platform ${target}";
  calxAssetHash = if target == "aarch64-linux" then calxArm64Hash else calxHash;
  # The release archive holds the compiler, runtime and std, but no C toolchain.
  calx = fetchurl {
    url = "https://github.com/ellipog/calx/releases/download/${calxRelease}/calx-${calxVersion}-${calxTarget}.tar.gz";
    hash = calxAssetHash;
  };
  wasmtimeStem =
    if target == "aarch64-linux" then "wasmtime-v${wasmtimeVersion}-aarch64-linux-c-api"
    else "wasmtime-v${wasmtimeVersion}-x86_64-linux-c-api";
  wasmtimeAssetHash = if target == "aarch64-linux" then wasmtimeArm64Hash else wasmtimeHash;
  wasmtime = fetchurl {
    url = "https://github.com/bytecodealliance/wasmtime/releases/download/v${wasmtimeVersion}/${wasmtimeStem}.tar.xz";
    hash = wasmtimeAssetHash;
  };
  # Libraries Calcite dlopen()s: libcurl.so.4 (calx_http.c) and Wasmtime's own deps.
  runtimeLibs = [ curl openssl zlib stdenv.cc.cc.lib ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "calcite";
  version = "0-unstable-${src.shortRev or src.rev or "src"}";
  inherit src;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    # nixpkgs' wrapped clang + lld find glibc headers and crt files by themselves,
    # which the unwrapped toolchain bundled with Calx does not on NixOS.
    llvmPackages.clang
    llvmPackages.lld
  ];
  buildInputs = [ stdenv.cc.cc.lib ];

  # The interpreter-patching of libwasmtime.so would change its pinned bytes; wrap instead.
  dontAutoPatchelf = true;
  dontStrip = true;
  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR CALX_CACHE=$TMPDIR/calx-cache
    mkdir calx-release
    tar -xzf ${calx} -C calx-release
    # autoPatchelf the compiler so it runs in the sandbox (needs only libc/libm).
    autoPatchelf calx-release/calx/bin
    export PATH=$PWD/calx-release/calx/bin:$PATH
    export CC=clang CXX=clang++
    calx build --release --verbose src/calcite.calx -o calcite
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 calcite $out/libexec/calcite
    tar -xJf ${wasmtime} -C $TMPDIR ${wasmtimeStem}/lib/libwasmtime.so
    install -Dm755 $TMPDIR/${wasmtimeStem}/lib/libwasmtime.so $out/libexec/libwasmtime.so
    autoPatchelf $out/libexec/calcite
    # Calcite looks for the sidecar beside its own executable (current_exe), and
    # CALCITE_WASMTIME overrides that. makeWrapper execs, so both agree.
    makeWrapper $out/libexec/calcite $out/bin/calcite \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
      --set CALCITE_WASMTIME $out/libexec/libwasmtime.so \
      --set-default SSL_CERT_FILE ${cacert}/etc/ssl/certs/ca-bundle.crt \
      --set-default CURL_CA_BUNDLE ${cacert}/etc/ssl/certs/ca-bundle.crt
    runHook postInstall
  '';

  passthru = {
    inherit calxRelease wasmtimeVersion calxArm64Hash wasmtimeArm64Hash;
    srcRev = src.rev or null;
    # calcite.fromGitHub { owner = "Nailington"; rev = "some-branch-or-sha"; hash = "sha256-..."; }
    fromGitHub =
      {
        owner ? "ellipog",
        repo ? "calcite",
        rev ? "main",
        hash ? lib.fakeHash,
      }:
      finalAttrs.finalPackage.override {
        src = (fetchFromGitHub { inherit owner repo rev hash; }) // {
          inherit rev;
          shortRev = builtins.substring 0 7 rev;
        };
      };
  };

  meta = {
    description = "Minecraft server written in Calx";
    homepage = "https://github.com/ellipog/calcite";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
    mainProgram = "calcite";
  };
})
