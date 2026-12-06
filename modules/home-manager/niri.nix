{ osConfig, pkgs, ... }:
let
  niri = osConfig.programs.niri.package;

  # switch fails here if config.kdl does not parse, so a broken config never becomes the active one
  niriConfig = pkgs.runCommand "niri-config.kdl" { nativeBuildInputs = [ niri ]; } ''
    export HOME=$TMPDIR
    niri validate -c ${../../config/niri/config.kdl}
    cp ${../../config/niri/config.kdl} $out
  '';
in
{
  xdg.configFile."niri/config.kdl".source = niriConfig;

  # started from spawn-at-startup in config.kdl
  programs.waybar = {
    enable = true;
    settings.mainBar = {
      layer = "top";
      position = "top";
      modules-left = [ "niri/workspaces" "niri/window" ];
      modules-right = [ "pulseaudio" "network" "battery" "clock" ];
      clock.format = "{:%m/%d %H:%M}";
      battery.format = "BAT {capacity}%";
      network.format-wifi = "{essid}";
      network.format-disconnected = "offline";
      pulseaudio.format = "{volume}%";
    };
  };
}
