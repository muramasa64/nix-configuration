{ config, pkgs, ... }:
{
  home.file.".claude/settings.json".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix-configuration/config/claude/settings.json";

  home.file.".claude/CLAUDE.md".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix-configuration/config/claude/CLAUDE.md";

  home.file.".claude/skills" = {
    source = ../../../config/claude/skills;
    recursive = true;
  };

  home.file.".claude/skills/as-is-explainer".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/repos/github.com/cloudnative-co/cn-agent-skills/skills/as-is-explainer";

  home.file.".claude/skills/nihongo".source = "${pkgs.fetchFromGitHub {
    owner = "AnIT012";
    repo = "nihongo";
    rev = "d527f430fb13dfdb77f63bcbf308329203fa6940";
    sha256 = "sha256-M3fZmqDu8IRYjH4CFTK9GvLyQS1nnPscXoDbefvf9N4=";
  }}/nihongo";

  home.file.".claude/.i-have-adhd-always".text = "";
}
