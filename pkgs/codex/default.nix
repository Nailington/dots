{ lib
, stdenv
, fetchurl
, autoPatchelfHook
, installShellFiles
, versionCheckHook
}:

let
  arch = stdenv.hostPlatform.parsed.cpu.name;
in
stdenv.mkDerivation (finalAttrs: {
  pname = "codex";
  version = "0.177.4";

  src = fetchurl {
    url = "https://github.com/openai/codex/releases/download/rust-v${finalAttrs.version}/codex-package-${arch}-unknown-linux-musl.tar.gz";
    hash = {
      x86_64-linux = "sha256-VyPFHHFTLtSxT4QqE3ixZi7IkxZGE/Y5qmGmvbEySOk=";
      aarch64-linux = "sha256-cI+lU68AuwztNpW01GFReicnSqlbsNRDEGHnH5YsD5Q=";
    }.${stdenv.hostPlatform.system};
  };

  sourceRoot = ".";
  nativeBuildInputs = [ autoPatchelfHook installShellFiles ];
  buildInputs = [ stdenv.cc.cc.lib ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -a bin codex-package.json codex-path codex-resources "$out/"
    runHook postInstall
  '';

  preFixup = ''
    addAutoPatchelfSearchPath "$out/codex-resources/voice/lib"
  '';

  postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    installShellCompletion --cmd codex \
      --bash <("$out/bin/codex" completion bash) \
      --fish <("$out/bin/codex" completion fish) \
      --zsh <("$out/bin/codex" completion zsh)
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  meta = {
    description = "Lightweight coding agent that runs in your terminal";
    homepage = "https://github.com/openai/codex";
    changelog = "https://github.com/openai/codex/releases/tag/rust-v${finalAttrs.version}";
    license = lib.licenses.asl20;
    mainProgram = "codex";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
})
