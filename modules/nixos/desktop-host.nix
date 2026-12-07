{ pkgs, hostname, username, ... }:
{
  imports = [
    ./desktop-niri.nix
    ./keyboard.nix
    ./input-method.nix
  ];

  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  # home-manager sets LANG=ja_JP.UTF-8 (shared with macOS); the locale has to exist on the system too
  i18n.supportedLocales = [
    "C.UTF-8/UTF-8"
    "en_US.UTF-8/UTF-8"
    "ja_JP.UTF-8/UTF-8"
  ];

  networking.hostName = hostname;
  networking.networkmanager.enable = true;

  users.users.${username} = {
    isNormalUser = true;
    extraGroups = [ "wheel" "video" ];
    packages = with pkgs; [
      tree
      firefox
      jujutsu
    ];
  };

  environment.systemPackages = with pkgs; [
    vim
    wget
    git
  ];

  # Same as darwin: fish is the interactive shell (ghostty runs it), the login shell stays bash
  programs.fish.enable = true;

  system.stateVersion = "25.11";
}
