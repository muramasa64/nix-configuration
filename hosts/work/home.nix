{ inputs, config, pkgs, hostname, username, ... }:
let
  signingKey = "${config.home.homeDirectory}/.ssh/github_signing.pub";
in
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

  programs.git.signing = {
    format = "ssh";
    key = signingKey;
  };

  programs.jujutsu.settings = {
    signing = {
      backend = "ssh";
      key = signingKey;
      behavior = "drop";
    };
    revsets.git-sign-on-push = "~signed() & mine()";
  };

  launchd.agents.ssh-add-keychain = {
    enable = true;
    config = {
      ProgramArguments = [ "/usr/bin/ssh-add" "--apple-load-keychain" "-q" ];
      RunAtLoad = true;
    };
  };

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
