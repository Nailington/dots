{
  stdenvNoCC,
  lib,
  fetchurl,
  unzip,
}:

stdenvNoCC.mkDerivation rec {
  pname = "google-sans";
  version = "14.000";

  src = fetchurl {
    url = "https://github.com/googlefonts/googlesans/releases/download/v${version}/GoogleSans-v${version}.zip";
    hash = "sha256-0zjw509eq+rYaoW4ft9MxQzWVhGW2+Fz0dtBOelbPKc=";
  };

  sourceRoot = ".";
  nativeBuildInputs = [ unzip ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    find . -iname '*.tt[fc]' -exec install -Dm644 {} -t $out/share/fonts/truetype \;
    find . -iname '*.otf' -exec install -Dm644 {} -t $out/share/fonts/opentype \;
    runHook postInstall
  '';

  meta = with lib; {
    description = "Google Sans typeface";
    homepage = "https://github.com/googlefonts/googlesans";
    license = licenses.ofl;
    platforms = platforms.all;
  };
}
