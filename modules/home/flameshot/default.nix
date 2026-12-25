{ pkgs, ... }:

{
  home.packages = [ pkgs.flameshot ];

  xdg.configFile."flameshot/flameshot.ini".source = ./flameshot.ini;
}
