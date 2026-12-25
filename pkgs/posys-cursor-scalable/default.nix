{ stdenv
, lib
, fetchurl
}:

stdenv.mkDerivation rec {
  pname = "posys-cursor-scalable";
  version = "1.3";

  srcs = lib.mapAttrsToList (variant: hash: fetchurl {
    url = "https://github.com/Morxemplum/posys-cursor-scalable/releases/download/v${version}/hyprcursor_${variant}_v${version}.tar.gz";
    inherit hash;
  }) {
    white = "sha256-oSsCYqgear3A2SafJhwG4uDCBD4JUb1lBlzYFtxIDoY=";
    black = "sha256-/NFhpZ6Gm9sWN8SOvbne3GXaG1iKjmQTQj7bnlF5JQI=";
    mono = "sha256-by8HJLNBCN9oNJDZegOUQEbgRfe5EOTDJod8Ew0CiRo=";
    mono_black = "sha256-7Pw44roBiev/lKC/KfyNhVA08Vj7zLfMyt0MNwXponQ=";
  };

  sourceRoot = ".";

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/icons
    cp -r theme_Posys-Cursor-Scalable* $out/share/icons/
    runHook postInstall
  '';

  meta = with lib; {
    description = "Posy's Cursor theme made scalable with SVGs for Hyprland (hyprcursor)";
    homepage = "https://github.com/Morxemplum/posys-cursor-scalable";
    license = licenses.mit;
    platforms = platforms.linux;
  };
}
