{ pkgs, hostname, username, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/desktop-niri.nix
    ../../modules/nixos/keyboard.nix
    ../../modules/nixos/input-method.nix
  ];

  hardware.asahi.enable = true;

  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = false;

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
      kitty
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

  programs.hyprland.enable = true;

  system.stateVersion = "25.11";
}
