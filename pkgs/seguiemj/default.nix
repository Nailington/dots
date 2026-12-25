{ stdenvNoCC, lib }:

stdenvNoCC.mkDerivation {
  pname = "seguiemj";
  version = "unstable";

  src = ./seguiemj.ttf;

  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm644 $src $out/share/fonts/truetype/seguiemj.ttf
    runHook postInstall
  '';

  meta = with lib; {
    description = "Segoe UI Emoji font";
    platforms = platforms.all;
  };
}
