{ lib, pkgs, ... }:
{
  home.sessionPath = lib.mkBefore [
    "/opt/homebrew/bin"
    "/opt/homebrew/sbin"
  ];

  home.sessionVariables = {
    PIP_CERT = "/Library/Application Support/Netskope/STAgent/data/nscacert.pem";
  };

  home.packages = with pkgs; [
    mas
  ];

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
}
