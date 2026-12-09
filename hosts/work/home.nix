{ inputs, config, pkgs, hostname, username, ... }:
{
  imports = [
    ../../modules/home-manager/common.nix
    ../../modules/home-manager/darwin.nix
    ../../modules/home-manager/programs/claude.nix
    ../../modules/home-manager/programs/herdr.nix
  ];

  home.username = username;
  home.homeDirectory = "/Users/${username}";

  programs.gh.enable = true;

  home.packages = with pkgs; [
    awscli2
    claude-code
    duckdb
    inputs.asana-omnifocus-sync.packages.${pkgs.stdenv.hostPlatform.system}.default
    lemminx
    python3
    utm
  ];
}
