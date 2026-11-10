{ config, lib, pkgs, ... }:
let
  dotfiles = "${config.home.homeDirectory}/.config/nix-configuration";
  profileBin = "${config.home.profileDirectory}/bin";
  fileViewer = {
    repo = "smarzban/herdr-file-viewer";
    # 第三者コードのため、動作実績のあるコミットに固定する
    rev = "8f2644cb3991ad8f8be608f01dabd8b9881919c0";
  };
  appConfig = name: {
    source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/herdr-app/${name}";
  };
in
{
  home.packages = with pkgs; [
    herdr
    hunk
    jq
  ];

  xdg.configFile = {
    # config.toml は古い世代の GC 後も残るため、ストアではなくプロファイルのパスを書く
    "herdr/config.toml" = {
      text =
        builtins.replaceStrings
          [ "__HOME__" "__SHELL__" "__HUNK__" ]
          [ config.home.homeDirectory "${profileBin}/fish" "${profileBin}/hunk" ]
          (builtins.readFile ../../../config/herdr/config.toml);
      onChange = ''
        ${pkgs.herdr}/bin/herdr server reload-config >/dev/null 2>&1 || true
      '';
    };
    # ログイン扱いになるか不明なため -l を明示する
    "herdr-core/config.toml".text = ''
      shell = ["${profileBin}/fish", "-l"]
    '';
    # Herdr アプリの設定画面から保存できるよう、書き込めるリンクにする
    "herdr-app/settings.json" = appConfig "settings.json";
    "herdr-app/keys.json" = appConfig "keys.json";
    "herdr-app/themes/ayu-mirage.json" = appConfig "themes/ayu-mirage.json";
  };

  home.file."bin/herdr-unread" = {
    source = ../../../config/herdr/herdr-unread;
    executable = true;
  };

  # 導入済みなら何もしない。ネットワークの失敗で switch を止めないよう、失敗は警告にとどめる
  home.activation.herdrExtensions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    (
      export PATH="${lib.makeBinPath [ pkgs.herdr pkgs.jq pkgs.git ]}:/usr/bin:/bin:$PATH"
      if ! herdr plugin list --json 2>/dev/null \
          | jq -e --arg rev ${fileViewer.rev} \
            '.result.plugins[] | select(.plugin_id == "herdr-file-viewer" and .source.resolved_commit == $rev)' >/dev/null; then
        run herdr plugin install ${fileViewer.repo} --ref ${fileViewer.rev} --yes \
          || warnEcho "herdr: plugin の導入に失敗: ${fileViewer.repo}"
      fi
      targets=claude
      if [ -x "${profileBin}/codex" ] || command -v codex >/dev/null; then targets="$targets codex"; fi
      for t in $targets; do
        if ! herdr integration status 2>/dev/null | grep -q "^$t: current"; then
          run herdr integration install "$t" || warnEcho "herdr: $t integration の導入に失敗"
        fi
      done
    )
  '';
}
