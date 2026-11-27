{ inputs, config, lib, pkgs, ... }:
{
  programs.home-manager.enable = true;

  home.stateVersion = "25.11";

  imports = [
    ./programs/direnv.nix
    ./programs/fish.nix
    ./programs/fzf.nix
    ./programs/ghostty.nix
    ./programs/git.nix
    ./programs/jj.nix
    ./programs/starship.nix
  ];

  home.sessionPath = [
    "/opt/homebrew/bin"
    "/opt/homebrew/sbin"
    "$HOME/.local/bin"
    "$HOME/bin"
  ];

  home.sessionVariables = {
    LANG = "ja_JP.UTF-8";
    XDG_CONFIG_HOME = "$HOME/.config";
    PIP_CERT = "/Library/Application Support/Netskope/STAgent/data/nscacert.pem";
    devbox_no_prompt = "true";
    EDITOR = "nvim";
    MANPAGER = "nvim +Man!";
  };

  home.packages = with pkgs; [
    # inputs.starship-jj.packages.${pkgs.stdenv.hostPlatform.system}.default
    bash
    bat
    comma
    curl
    delta
    devenv
    diffedit3
    diffnav
    dust
    eza
    fd
    fzf
    git
    git-filter-repo
    jd-diff-patch
    lua-language-server
    mas
    neovim
    neovim-remote
    nix-output-monitor
    nixd
    nixfmt
    # nushell
    nvd
    ripgrep
    sd
    tree-sitter
    typescript-language-server
    vscode-langservers-extracted
  ];

  xdg.configFile = {
    # "starship-jj".source = ../../config/starship-jj;
    "nvim".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/repos/dotfiles-nvim";
  };

  # Karabiner-Elements writes karabiner.json itself, so it must be a regular
  # writable file, not a symlink into the nix store.
  home.activation.installKarabinerConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    karabiner_src=${../../config/karabiner/karabiner.json}
    karabiner_dst="$HOME/.config/karabiner/karabiner.json"

    run mkdir -p "$HOME/.config/karabiner"
    if [ -L "$karabiner_dst" ]; then
      run rm "$karabiner_dst"
    elif [ -f "$karabiner_dst" ] && ! cmp -s "$karabiner_src" "$karabiner_dst"; then
      run cp -p "$karabiner_dst" "$karabiner_dst.pre-switch"
    fi
    run install -m 600 "$karabiner_src" "$karabiner_dst"
  '';

  home.activation.setConfigDirPermissions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    chmod 700 "$HOME/.config"
  '';
}
