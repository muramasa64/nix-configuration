{ config, pkgs, ... }:
{
  programs.niri.enable = true;

  # Both sessions stay selectable: niri (new) and Hyprland (kept until niri is verified)
  services.greetd = {
    enable = true;
    settings.default_session = {
      command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --remember-session --sessions ${config.services.displayManager.sessionData.desktops}/share/wayland-sessions";
      user = "greeter";
    };
  };

  environment.systemPackages = with pkgs; [
    xwayland-satellite
    fuzzel
    mako
    swaylock
    swayidle
    swaybg
    brightnessctl
    wl-clipboard
  ];

  services.udev.packages = [ pkgs.brightnessctl ];

  # programs.niri does not start a polkit authentication agent
  systemd.user.services.polkit-kde-agent = {
    description = "KDE polkit authentication agent";
    wantedBy = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1";
      Restart = "on-failure";
    };
  };

  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    udev-gothic-nf
  ];
}
