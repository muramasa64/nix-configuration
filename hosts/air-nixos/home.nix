{ config, pkgs, hostname, username, ... }:
{
  imports = [
    ../../modules/home-manager/common.nix
    ../../modules/home-manager/niri.nix
  ];
  home.username = username;
  home.homeDirectory = "/home/${username}";
}
