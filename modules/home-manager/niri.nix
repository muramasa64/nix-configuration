{ osConfig, pkgs, ... }:
let
  niri = osConfig.programs.niri.package;
  asahi = osConfig.hardware.asahi.enable or false;

  # Without Asahi (the UTM VM) the DCP workaround, the apple-panel-bl brightness keys and Mod+Shift+B are dropped.
  # config.kdl itself is untouched so that the air-nixos derivation does not change.
  baseConfig = ../../config/niri/config.kdl;
  withoutAsahi = pkgs.runCommand "niri-config-without-asahi.kdl" { nativeBuildInputs = [ pkgs.gnused ]; } ''
    sed \
      -e '/Workaround for https:\/\/github.com\/AsahiLinux/,/sleep 3; niri msg action power-off-monitors/d' \
      -e '/The device is pinned and the command goes through sh/,+2d' \
      -e '/Same DPMS cycle as the startup workaround/,/Power cycle the panel/d' \
      ${baseConfig} > $out
    if grep -q -e apple-panel-bl -e AsahiLinux -e 'Power cycle the panel' $out; then
      echo "Asahi-only lines are left in the niri config" >&2
      exit 1
    fi
  '';
  configFile = if asahi then baseConfig else withoutAsahi;

  # switch fails here if config.kdl does not parse, so a broken config never becomes the active one
  niriConfig = pkgs.runCommand "niri-config.kdl" { nativeBuildInputs = [ niri ]; } ''
    export HOME=$TMPDIR
    niri validate -c ${configFile}
    cp ${configFile} $out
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
