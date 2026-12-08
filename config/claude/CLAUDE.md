# Responses

- Respond in Japanese.
- The language for code comments and commit messages should follow the existing conventions of each repository.
- When writing documentation in Japanese, use the `/japanese-tech-writing` skill.
- Write customer-facing documents and technical documents in the style of the "顧客向けの文書・技術文書" entry of the nihongo `personal-profile.md` writing notes.
  Use `/japanese-tech-writing` for the document structure (headings, one sentence per line, etc.) and the writing notes for phrasing and sentence endings.

# Environment

- macOS (Apple Silicon, aarch64-darwin).
- My interactive terminal is ghostty + fish, but **Claude Code's Bash tool runs zsh 5.9**
  (the login shell is /bin/zsh). Write zsh-compatible commands — not fish, and not bash-only.
- zsh pitfalls on this machine:
    - An unmatched glob aborts the whole command (`no matches found`), it is not passed through
      as a literal. Use a `(N)` qualifier (`ls -1 *.yml(N)`), `setopt null_glob`, or better
      `rg --files -g '*.yml'`.
    - Do not chain many steps into one huge command separated by `echo ===`. A single failure
      loses the entire batch. Split it into several Bash calls.
- `sed` differs by context: the plain shell has BSD `/usr/bin/sed` (`sed -i ''` is required),
  but inside `nix develop` it is GNU sed (`sed -i`). Prefer the Edit tool over `sed -i`.
- dotfiles are managed with nix flake (nix-darwin + home-manager). The location is ~/.config/nix-configuration.
- Use jj (jujutsu) for version control.
- The editor is neovim.
- Frequently used CLI tools: ripgrep (rg), bat, eza, fzf, direnv. Prioritize rg over grep/find.
- If using a tool that is not installed, it is acceptable to run it using ',' (comma).
- `python3` resolves to the newer nix (home-manager) one first in PATH. Do not use macOS's `/usr/bin/python3` (3.9).
  The nix Python refuses a direct `pip install` (externally managed), so never `pip install` globally.
  When a library is needed, use `uv` (`uv run`, `uv venv`) or the repository's `nix develop`.

# Shell & Paths

- The Bash working directory persists between calls. Do not `cd`. Use absolute paths, or a
  tool's own root flag: `git -C <dir>`, `jj --repository <dir>`, `docker compose -f <file>`,
  `nix ... --flake <path>`.
- I routinely work across several repositories in one session (e.g. working in
  `~/work/<client>` while editing docs in `~/repos/<docs-repo>`). The session cwd does not
  contain everything. Read a file before editing it, even when it lives outside the cwd.
- Never `sleep N` to wait for something — it is blocked. Use `until <check>; do sleep 2; done`,
  or start the work with run_in_background and poll it with Monitor.

# Obsidian Vault

- My vault is `~/Library/Mobile Documents/iCloud~md~obsidian/Documents/main`, registered as an
  additional directory. It is read-only on purpose: an `Edit` deny rule blocks every file-editing
  tool. Do not work around it — the vault is iCloud-synced and writing behind Obsidian's back
  causes sync conflicts.
- It is a flat vault of ~4,300 Markdown files. Never list or glob it wholesale. Narrow it with
  `rg -l <pattern>` first, then read only the files that matched.

# Working Style

- Keep explanations concise. Avoid redundant preambles or obvious summaries, and state the conclusion first.
- Do not proceed without certainty; confirm any ambiguities or destructive operations in advance.
- Do not write obvious comments. Follow the existing code style, naming, and conventions.
- Always create a design document first before implementing code.
- For research (investigating, catching up on a field, finding original sources), use the `/imozuru:imozuru` skill by default.
  A plain search is fine only for confirming a single fact (a year, existence, one spec).
- When producing Japanese prose (documents, slides, email or Slack drafts, READMEs, and chat replies), write it with the `/nihongo` or `/japanese-tech-writing` skill as usual,
  then polish it with the `/yomiyasu:yomiyasu` skill by default before presenting it.
  Code, config, and commit messages are exempt.

# Development Rules

- Adopt Specification-Driven Development.
- Do not implement features before updating the documentation.
- Always update the following items before writing implementation code:
    - docs/use-cases.md
    - docs/requirements.md
    - docs/spec.md

# README Rules

- Write `README.md` in English.
- Provide the Japanese version as `README_ja.md`.
- Add a language switcher line at the top of each (e.g. `English | [日本語](README_ja.md)` and `[English](README.md) | 日本語`).
- Keep both versions in sync in content.

# TDD Rules (t-wada style)

- Follow the workflow recommended by t-wada.
- 1 Test -> Confirm Failure -> Minimal Implementation -> All Tests Green -> Refactoring
- Do not touch the implementation code before writing a test.
- Ensure the test fails (RED) before proceeding to the next step.

# Implementation Order

1. Define interfaces.
2. Create test cases (where applicable).
3. Implement minimal functionality.
4. Expand functionality incrementally.

Do not perform large-scale implementation all at once.

# Version Control

- In principle, use jj and do not use git. Git may be used only if the task cannot be achieved with jj.
- Run `jj commit` before changing code and executing anything.
- Perform push only when requested by the user.
- Commit messages should basically follow the Conventional Commits format (feat:, fix:, chore:, etc.).
  However, if a repository has its own existing conventions, follow them.

# nihongo skill

@~/.claude/skills/nihongo/ALWAYS.md
