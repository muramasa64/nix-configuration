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

  networking.hostName = hostname;
  networking.networkmanager.enable = true;
  networking.networkmanager.wifi.backend = "iwd";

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

  programs.hyprland.enable = true;

  system.stateVersion = "25.11";
}
