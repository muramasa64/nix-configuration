{ config, lib, pkgs, hostname, username, ... }:
{
  imports = [
    ../../modules/home-manager/common.nix
    ../../modules/home-manager/niri.nix
  ];
  # The shared ghostty settings use font-size 14 (Mac); the Air screen is smaller
  programs.ghostty.settings.font-size = lib.mkForce 12;

  home.username = username;
  home.homeDirectory = "/home/${username}";
}
