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

  # replaces waybar, mako, fuzzel, swaylock, swayidle and swaybg; the package and recommended services come from modules/nixos/desktop-niri.nix
  programs.noctalia = {
    enable = true;
    systemd.enable = true;
    settings = {
      theme = {
        mode = "dark";
        source = "builtin";
        builtin = "Tokyo-Night";
      };
      # same flat color as the former swaybg
      wallpaper.fill_color = "#1a1b26";
      bar.main = {
        start = [ "launcher" "workspaces" "active_window" ];
        center = [ ];
        end = [ "tray" "notifications" "network" "volume" "battery" "clock" "control-center" ];
      };
      widget.clock.format = "{:%m/%d %H:%M}";
      # same 10 minutes as the former swayidle; lock before suspend is on by default
      idle.behavior.lock = {
        timeout = 600;
        action = "lock";
        enabled = true;
      };
    };
  };
}
