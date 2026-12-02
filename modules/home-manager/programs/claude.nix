{ inputs, config, ... }:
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

  home.file.".claude/skills/nihongo".source = "${inputs.nihongo}/nihongo";

  home.file.".claude/skills/work-inbox".source = "${inputs.work-inbox}";

  home.file.".claude/.adhd-report-always".text = "";
}
