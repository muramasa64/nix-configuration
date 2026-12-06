# 仕様

`requirements.md` を満たす設定の仕様。詳しい調査と手順書は `~/.claude/plans/m1-air-nixos-niri.md`、キーボードは `~/.claude/plans/linux-keyboard-dvorak.md` にある。この文書は、リポジトリに入れる内容を決める。

実装の状態の記号：【済】実装済み、【予定】まだ実装していない。確かさの記号：【確認済み】出典で読んだ、【推測】根拠はあるが検証していない、【未確認】調べていない。

## 1. ホストとディレクトリ

| ホスト | 機械 | OS | ユーザー | 状態 |
|---|---|---|---|---|
| `test` | MacBook Air M1 | macOS | `kazuhiko` | 既存 |
| `work` | MacBook Pro M5 | macOS | `isobe` | 既存 |
| `home` | MacBook Pro M1 | macOS | `kazuhiko` | 既存 |
| `air-nixos` | `test` と同じ Air | NixOS（aarch64-linux） | `kazuhiko` | 骨組み【済】。`hardware-configuration.nix` と最小の `default.nix`（既存の configuration.nix 相当）は【済】 |

```
hosts/air-nixos/default.nix                 NixOS のシステム設定
hosts/air-nixos/home.nix                    home-manager（common.nix と共有）
hosts/air-nixos/hardware-configuration.nix  インストール時に生成した物を入れる
modules/nixos/common.nix                    darwin/common.nix の共通部分に相当
modules/nixos/home-manager.nix              darwin/home-manager.nix の NixOS 版
modules/nixos/desktop-niri.nix              niri、greetd、周辺パッケージ
modules/nixos/keyboard.nix                  XKB（TTY 用）、uinput、xremap
modules/nixos/input-method.nix              fcitx5 と Mozc
modules/home-manager/niri.nix               KDL の検証と配置
modules/home-manager/darwin.nix             common.nix から切り出した macOS 専用部分【済】
config/niri/config.kdl
```

## 2. flake

- input を 2 つ足す。どちらも `inputs.nixpkgs.follows = "nixpkgs"`。`xremap-flake` の `follows` が通るかは【未確認】。
  - `nixos-apple-silicon`：`github:nix-community/nixos-apple-silicon`
  - `xremap-flake`：`github:xremap/nix-flake`
- `mkNixosSystem { hostname, username, system ? "aarch64-linux" }` を `mkDarwinSystem` と並べる。modules は次のとおり。
  - `{ nixpkgs.hostPlatform = system; }`
  - `./hosts/${hostname}/default.nix`
  - `./modules/nixos/home-manager.nix`
  - `inputs.home-manager.nixosModules.home-manager`
  - `inputs.nixos-apple-silicon.nixosModules.default`
  - `inputs.nix-index-database.nixosModules.nix-index`（名前は【推測】）
- `nixosConfigurations."air-nixos" = mkNixosSystem { hostname = "air-nixos"; username = "kazuhiko"; };`
- `systems` に `aarch64-linux` は足さない。`perSystem` を使っていないので、`nixosConfigurations` の定義には影響しない【確認済み（コードの読み取り）】。
- `nixosModules.default` は `apple-silicon-support` を指す【確認済み】。`hardware.asahi.enable = true;` を明示する（2026-07-30 以降は明示しないと警告が出る）。

## 3. home-manager の共有と macOS 専用部分の分離

`modules/home-manager/common.nix` から次を `modules/home-manager/darwin.nix` に移す。

- `home.sessionPath` の `/opt/homebrew/bin` と `/opt/homebrew/sbin`
- `home.sessionVariables.PIP_CERT`（Netskope の macOS のパス）
- `home.activation.installKarabinerConfig`
- パッケージ `mas`

`common.nix` には、Linux でも使える部分（`$HOME/.local/bin` と `$HOME/bin` の sessionPath、その他の sessionVariables、パッケージ、`nvim` のリンク、`setConfigDirPermissions`）を残す。`hosts/test`、`hosts/work`、`hosts/home` の `home.nix` は `darwin.nix` を import する。

`PATH` の並び順と、activation の依存関係（`entryAfter [ "linkGeneration" ]`）は、切り出しの前後で変えない。

## 4. work の linux-builder

`hosts/work/default.nix` に `nix.linux-builder` を足す。二段階で入れる。

第 1 段【済】：`nix.linux-builder.enable = true;`。VM の設定は既定のまま。モジュールの説明に「まず設定を変えずに使う。変えるとビルダー自身をビルドできなくなることがある」とあるため【確認済み】。

第 2 段【済（ビルドまで。switch は利用者）】。第 1 段の switch 後に、`nix daemon` 経由で aarch64-linux のビルドが linux-builder に回ることを確認した【確認済み】：

```nix
nix.linux-builder = {
  enable = true;
  maxJobs = 4;
  config = {
    virtualisation.cores = 12;
    virtualisation.darwin-builder.memorySize = 24 * 1024;
    virtualisation.darwin-builder.diskSize = 100 * 1024;
  };
};
```

オプション名と単位（MiB）、VM の既定値（コア 1、メモリ 3072 MiB、ディスク 20480 MiB）は、work の設定を評価して確かめた【確認済み】。数値の根拠は次のとおりで、実測ではない【推測】。

- コア 12：work の Mac は 18 コア（`hw.ncpu`）。カーネルのビルドは並列度に比例して速くなるので、ホストの作業を残して 12 を渡す。
- メモリ 24 GiB：ホストは 64 GiB。カーネル（Rust 付き）のリンクと、並行する derivation のために、既定の 3 GiB では足りないと見込む。
- ディスク 100 GiB：カーネルのビルド木、stdenv、rustc、LLVM、nixpkgs 全体の閉包を置く。qcow2 は疎なので、ホストの空きは使った分だけ減る【推測】。
- `maxJobs = 4`：同時に走る derivation の数。コア数より小さくして、メモリを使い切らないようにする。

既存の `/var/lib/linux-builder/nixos.qcow2` は、ディスクの大きさを変えても古い大きさのまま残る。反映するには、デーモンを止めてこのファイルを消し、VM を作り直す。

`nix daemon` が `builder@linux-builder` を使うことは確認した。接続には `/etc/nix/machines` の `publicHostKey`（7 列目）が使われるので、`known_hosts` の設定は要らない【推測。`sudo ssh` で手動接続したときだけ、ホストキーの確認が出る】。Netskope の証明書で VM 内の取得が失敗したら、`nix.settings.builders-use-substitutes = lib.mkForce false;` で、ホストの Nix に取得させる。

## 5. niri

- `programs.niri.enable = true;`（nixpkgs。26.04）。モジュールは portals（gnome と gtk、Secret は gnome-keyring）、polkit の有効化、`pam.services.swaylock`、`dconf` を用意する。polkit の認証エージェントと XWayland は用意しない【確認済み】。
- ログイン：`services.greetd` の `default_session.command` を `tuigreet --time --remember --cmd niri-session`、`user = "greeter"` とする。`pkgs.tuigreet` の属性名は【未確認】。
- パッケージ：`xwayland-satellite`（0.7 以上が必要、nixpkgs は 0.8.3）、`fuzzel`、`mako`、`waybar`、`swaylock`、`swayidle`、`swaybg`、`brightnessctl`、`wl-clipboard`、polkit のエージェント（属性名は【未確認】）。ターミナルは ghostty で、動かなければ foot。
- KDL：`config/niri/config.kdl` を `pkgs.runCommand` で `niri validate -c` にかけてから `~/.config/niri/config.kdl` に置く（store に入れる。検証に失敗したら switch が失敗する）。`niri validate` の動作は【未確認】。
- 主レンダーデバイスの誤検出で黒画面になる場合は、`debug { render-drm-device "/dev/dri/renderD128" }` を書く（番号は `ls -l /dev/dri/` で決める）。【確認済み（niri の wiki）】

## 6. キーボードと入力メソッド

詳細はキーボード設計書の 3 節と 4 節。実装時はそこから `modules/nixos/keyboard.nix` と `modules/nixos/input-method.nix` に移す。

- XKB：`layout = "us"`、`variant = "dvorak"`、`options = "caps:none"`。`services.xserver.xkb` と `console.useXkbConfig = true`（TTY 用）、`config/niri/config.kdl` の `input.keyboard.xkb`（niri 用）の二か所に、同じ値を書く。
- xremap：`services.xremap` を `enable`、`withNiri = true`、`serviceMode = "user"`、`userName = username` で有効にする。`systemd.user.services.xremap.after = [ "niri.service" ]` を足す。
  - modmap：`YEN` と `RO` を `GRAVE` に。`SPACE` は `held = SHIFT_L`、`alone = SPACE`。
  - keymap：左 Option（`Alt_L`）と j k l i u o を矢印、Home、End に。`C-j` を Backspace に。端末（`application.not`）を除いて Emacs 風 Ctrl。
  - 端末の app_id：`com.mitchellh.ghostty`、`foot`、`Alacritty`。
  - 未確認の書き方：`Alt_L-` の左右の一致、`application.not` の正規表現のリスト、リストでの出力、`alone_timeout_millis`。
- fcitx5：`i18n.inputMethod` で fcitx5（`waylandFrontend = true`）、`fcitx5-mozc`、`fcitx5-gtk`。かな（`Hangul`）で有効、英数（`Hangul_Hanja`）で無効。キーシム名は実機で確かめる。`spawn-at-startup "fcitx5" "-d"` を KDL に書く。

## 7. Air へのインストールと反映

NixOS が入っていない Air には `docs/install-nixos-apple-silicon.md`（14 段）、すでに NixOS が入っている Air には `docs/migrate-existing-nixos.md` を使う。以下は新規に入れる場合の要点：

1. バックアップとローカルスナップショットの削除。macOS が 27 より前であることを確認する。
2. リリース ISO（`nixos-26.11.20260723.e2587ca-apple-silicon-release-2026-07-30.iso`）を USB に書く。
3. Asahi インストーラーで macOS を縮め、`UEFI environment only` で `NixOS` を作り、permissive security にする。
4. USB から起動し、最小の `configuration.nix`（`hardware.asahi.enable`、`systemd-boot`、iwd、openssh、`trusted-users`）で `nixos-install`。
5. work の Mac で `nix build .#nixosConfigurations.air-nixos.config.system.build.toplevel --no-update-lock-file` を実行し、`nix copy --to ssh-ng://kazuhiko@<Air>` で送る。
6. Air で `sudo nixos-rebuild switch --flake .#air-nixos --no-update-lock-file`。work の Mac と同じコミットで行う。

## 8. 検証方法

- darwin：`darwin-rebuild build --flake .#test`、`#work`、`#home` を、変更の前後で実行して比較する（`nix store diff-closures`）。switch はしない。
- NixOS：`nix flake check` で評価できる範囲を確かめる。`hardware-configuration.nix` が無い間は、`air-nixos` のビルドは通らなくてよい。
- 実機で確かめる項目は設計書の 5 節とキーボード設計書の 6 節に書いた。
