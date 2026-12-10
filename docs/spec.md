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
| `air-nixos-vm` | `work` の UTM の VM | NixOS（aarch64-linux） | `kazuhiko` | 【予定】。10 節 |

```
hosts/air-nixos/default.nix                 NixOS のシステム設定
hosts/air-nixos/home.nix                    home-manager（common.nix と共有）
hosts/air-nixos/hardware-configuration.nix  インストール時に生成した物を入れる
modules/nixos/common.nix                    darwin/common.nix の共通部分に相当
modules/nixos/home-manager.nix              darwin/home-manager.nix の NixOS 版
modules/nixos/desktop-niri.nix              niri、greetd、周辺パッケージ
modules/nixos/desktop-host.nix               air-nixos と air-nixos-vm に共通の部分【予定】
hosts/air-nixos-vm/                         UTM の VM 用ホスト【予定】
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
- ghostty の `font-size`：共通設定（`modules/home-manager/programs/ghostty.nix`）は 14 で、Mac の 3 ホストはそのまま。`air-nixos` だけ `hosts/air-nixos/home.nix` で `programs.ghostty.settings.font-size = lib.mkForce 12;` として上書きする。ほかの設定（フォント、テーマ、keybind など）は共通のまま。反映は ghostty の設定の再読込（共通設定で `ctrl+shift+.` を `reload_config` に割り当て済み。ghostty の既定は `Ctrl+Shift+,`）か、ghostty の再起動。
- Ghostty の D-Bus サービス：`hosts/air-nixos/home.nix` で `programs.ghostty.systemd.enable = false;` にする。home-manager が作る同名のサービスファイルと、パッケージのサービスファイルの二重登録を避けるため（10.8 節）。
- ログイン：`services.greetd` の `default_session.command` を `tuigreet --time --remember --cmd niri-session`、`user = "greeter"` とする【済】。セッションは niri だけ（評価で `sessionPackages` が niri のみ【確認済み】）。Hyprland は 2026-12-07 に外した（`programs.hyprland` と `kitty`）。`pkgs.tuigreet` は 0.11.2 で存在する【確認済み】。
- パッケージ：`xwayland-satellite`（0.7 以上が必要、nixpkgs は 0.8.3）、`brightnessctl`、`wl-clipboard`。どれも `modules/nixos/desktop-niri.nix` で入れる。polkit のエージェントは `kdePackages.polkit-kde-agent-1`（6.8.4）を systemd のユーザーサービスで起動する【済】。ターミナルは ghostty で、動かなければ foot。`spawn-at-startup` は fcitx5 と、Asahi の DCP の回避策（画面の電源の入れ直し）だけにする。ユーザーを `video` グループに入れ、`brightnessctl` の udev ルールを入れた。
- シェル（Noctalia、FR-16）：バー、ランチャー、コントロールセンター、通知、スクリーンロック、壁紙、アイドル時のロックを受け持つ。nixpkgs の `noctalia` は 5.6.0 で、`aarch64-linux` の成果物が cache.nixos.org にある【確認済み。Asahi の実機で動くかは未確認】。
  - 入れ方：`modules/nixos/desktop-niri.nix` で、NixOS の `programs.noctalia.enable` と `programs.noctalia.recommendedServices.enable` を有効にする。前者はパッケージと freedesktop のサウンドテーマを入れ、後者は NetworkManager、Bluetooth、UPower、power-profiles-daemon を `mkDefault` で有効にする（NetworkManager は `hosts/air-nixos/default.nix` で有効済み）。設定は `modules/home-manager/niri.nix` の home-manager の `programs.noctalia.settings` に Nix の attrset で書き、`~/.config/noctalia/config.toml` として store に入る。`checkConfig`（既定で有効）がビルド時に `noctalia config validate` で検証する。home-manager の `programs.noctalia.systemd.enable` でユーザーサービスを作り、`graphical-session.target` で起動する。niri の `spawn-at-startup "noctalia"` は使わない。
  - 置き換えるもの：waybar（バー）、mako（通知）、fuzzel（ランチャー）、swaylock（ロック）、swayidle（アイドルと、スリープ前のロック）、swaybg（壁紙）。これらのパッケージ、設定、起動は外す。ロック画面は PAM の `login` サービスで認証する（Noctalia の既定で、NixOS には常にある）。`programs.niri` が用意する `pam.services.swaylock` は残るが、使われない。
  - 残すもの：`brightnessctl` の輝度キー（Asahi の `apple-panel-bl` を明示している。Noctalia の輝度の自動検出は Asahi で確かめていない）、DCP の回避策（`niri msg action power-off-monitors` と `power-on-monitors`）、polkit のエージェント（`kdePackages.polkit-kde-agent-1`。Noctalia にも `shell.polkit_agent` があるが、既定の `false` のままにして二重にしない）、fcitx5、`wl-clipboard`、`xwayland-satellite`。
  - 設定：`theme` は `mode = "dark"`、`source = "builtin"`、`builtin = "Tokyo-Night"`。壁紙は画像を置かず、`wallpaper.fill_color = "#1a1b26"` の単色（今の swaybg の色）。バー（`bar.main`）は `start = ["launcher", "workspaces", "active_window"]`、`center = []`、`end = ["tray", "notifications", "network", "volume", "battery", "clock", "control-center"]`。時計の書式は今と同じ `{:%m/%d %H:%M}`。アイドルは `idle.behavior.lock` を `timeout = 600`、`action = "lock"`、`enabled = true`（今の swayidle と同じ 10 分）にする。`screen-off` と `suspend` は有効にしない（今の swayidle も画面オフとサスペンドをしていない）。スリープ前のロックは `lockscreen.lock_before_suspend` の既定（`true`、logind の `PrepareForSleep` で動く）に任せる。
  - キー割り当て（`config/niri/config.kdl`）：`Mod+D` は `noctalia msg panel-toggle launcher`、`Super+Alt+L` は `noctalia msg session lock`、音量の 3 キーは `noctalia msg volume-up`、`volume-down`、`volume-mute`（Noctalia の OSD が出る）。輝度の 2 キーは今の `brightnessctl` のまま。いずれも `spawn-sh` で呼ぶ。Noctalia の設定ウィンドウを浮動で開く `window-rule`（`app-id="dev.noctalia.Noctalia"`）と、通知のアクションに要る `debug { honor-xdg-activation-with-invalid-serial }` を足す（niri の公式の案内）。
  - 戻し方：Noctalia の変更を入れたコミットを `jj revert` して `switch` し直す。実機で switch できないほど壊れたときは、systemd-boot で前の世代（waybar の構成が入った世代）を選ぶ。
- KDL：`config/niri/config.kdl` を `pkgs.runCommand` で `niri validate -c` にかけてから `~/.config/niri/config.kdl` に置く（store に入れる。検証に失敗したら switch が失敗する）【済】。linux-builder の中で `niri validate` が通ること（`config is valid`）と、存在しないアクションを書くとビルドが失敗することを確かめた【確認済み】。
- 主レンダーデバイスの誤検出で黒画面になる場合は、`debug { render-drm-device "/dev/dri/renderD128" }` を書く（番号は `ls -l /dev/dri/` で決める）。【確認済み（niri の wiki）】

## 6. キーボードと入力メソッド

詳細はキーボード設計書の 3 節と 4 節。`modules/nixos/keyboard.nix` と `modules/nixos/input-method.nix` に移した【済】。

- XKB：`layout = "us"`、`variant = "dvorak"`、`options = "caps:none"`。`services.xserver.xkb` と `console.useXkbConfig = true`（TTY 用）、`config/niri/config.kdl` の `input.keyboard.xkb`（niri 用）の二か所に、同じ値を書く。
- xremap：`services.xremap` を `enable`、`withNiri = true`、`serviceMode = "user"`、`userName = username` で有効にする。`systemd.user.services.xremap.after = [ "niri.service" ]` を足す。
  - modmap：`YEN` と `RO` を `GRAVE` に。`SPACE` は `held = SHIFT_L`、`alone = SPACE`。
  - keymap：左 Option（`Alt_L`）と j k l i u o を矢印、Home、End に。`C-j` を Backspace に。端末（`application.not`）を除いて Emacs 風 Ctrl。
  - 端末の app_id：`com.mitchellh.ghostty`、`foot`、`Alacritty`。
  - 生成された設定を `xremap --validate-config` にかけて `Config is valid` を確認した【確認済み】。`Alt_L-` のキー名、`application.not` の正規表現のリスト、リストでの出力、`alone_timeout_millis` は、書式として受け付けられる。実際の動作（左だけに効くか、端末の除外が効くか）は実機で確かめる【未確認】。
- fcitx5：`i18n.inputMethod` で fcitx5（`waylandFrontend = true`）、`fcitx5-mozc`、`fcitx5-gtk`。かな（`Hangul`）で有効、英数（`Hangul_Hanja`）で無効。キーシム名は実機で確かめる。`spawn-at-startup "fcitx5" "-d"` を KDL に書く。

## 7. Air への反映（運用）

sshd は flake に入れない。次の 2 通りで反映する。

- カーネルが変わらない更新：work の Mac で変更を push する。Air で `jj git fetch` と `jj new main@origin` で追従して（`./nix-update.sh` がまとめて行う）、`sudo nixos-rebuild switch --flake path:. --no-update-lock-file`（または `boot`）を実行する。cache.nixos.org に無い物は Air が自分でビルドする。
- カーネルが変わる更新（`nix flake update` など）：Air で直接ビルドする。`sudo nixos-rebuild boot --flake path:.#air-nixos --no-update-lock-file --max-jobs 1 --cores 4` を電源につないで実行し、再起動する。数時間かかる見込みで、メモリが 8 GB なのでスワップを足す。手順と注意は `docs/migrate-existing-nixos.md` の 6.4 節。sshd は使わない。

カーネルが変わるかどうかは、`nix eval --raw path:.#nixosConfigurations.air-nixos.config.boot.kernelPackages.kernel.outPath` と、Air の `readlink /run/current-system/kernel` の store path を比べて分かる。

### 7.1 `nix-update.sh`

リポジトリ直下の `./nix-update.sh [ターゲット]` が、Mac（Darwin）と Air（Linux）の更新を担う。`uname -s` で分岐する。

- Darwin：従来のとおり。`nix flake update`、`nix-darwin` の switch、`nix store diff-closures` による差分表示、flake.lock の jj コミット（`nvd` によるパッケージの版の一覧付き）。コードは変えない。
- Linux（Air）：flake.lock は更新せず、jj でコミットもしない。ターゲットは引数、なければホスト名（`uname -n`、`air-nixos`）。
  1. jj で追従する。`.jj` が無ければ初回手順を案内して止める。作業コピー `@` が空で説明なしでなければ（ローカルの変更や説明がある）、止めて知らせる。`jj git fetch` のあと、main@origin にないローカルのコミット（`main@origin..@-`）があれば止めて知らせる。`@-` が main@origin でなければ `jj new main@origin` で移る（空で説明なしの `@` は jj が自動で捨てる）。すでに `@-` が main@origin なら何もしない。
  2. `nix eval` で、新しい構成の `boot.kernelPackages.kernel` の store path を求め、今のシステム（`/run/current-system/kernel`）と比べる。initrd と `kernel-params` が変わるかは、ビルド後に比べる。
  3. カーネルが変わるときは、ビルドに数時間かかる旨、電源接続、スリープ防止、スワップの注意を表示し、続行の確認を取る（`y` で続行）。
  4. `nix build path:.#nixosConfigurations.<target>.config.system.build.toplevel --no-update-lock-file --max-jobs 1 --cores 4`。`nom` があれば進捗表示に使う。なければ `--print-build-logs`。
  5. `nix store diff-closures <今のシステム> <新しいシステム>` で差分を表示する（Darwin と同じ）。
  6. カーネルが変わらず、initrd と `kernel-params` も変わらなければ `sudo nixos-rebuild switch --flake path:.#<target> --no-update-lock-file --max-jobs 1 --cores 4`。それ以外なら `boot` で入れ、再起動を案内する（自動では再起動しない）。
- テスト用の環境変数：`NIX_UPDATE_OS`（`uname -s` の代わり）、`NIX_UPDATE_CURRENT_SYSTEM`（`/run/current-system` の代わり）、`NIX_UPDATE_DRY_RUN`（設定すると jj の取得と移動、確認の入力、`sudo nixos-rebuild` を実行せず、表示だけにする）。
- `NIX_UPDATE_SYNC_ONLY`：設定すると、jj で追従したところで終了する（ビルドと switch をしない。jj の部分だけを試すためのテスト用）。
- 初回の jj 化（Air、1 回だけ）：`git clone` した `~/.config/nix-configuration` で、`git status` がきれいなことを確かめてから、`jj git init --colocate`、`jj bookmark track main@origin` を実行する。`jj git init --colocate` は、git の履歴と `origin` の追跡ブランチを取り込み、`trunk()` を `main@origin` にする。`main` は最初は `main@origin` を追跡しないので、`jj bookmark track main@origin` が要る（実行すると `main` が `main@origin` まで進む）。jj の user 設定（名前、メール、pager など）は home-manager の `programs.jujutsu` で、`~/.config/jj/config.toml` に入る。jj のバージョンは Mac と Air で同じ（0.47.1）【確認済み】。
- flake は `path:.` のままでよい。`path:` はディレクトリごと（`.jj` と `.git` を含めて約 20 MB）を store にコピーするが、jj の作業コピーに未追跡のファイルがあっても評価に入る。git 管理の flake（`.`）は、`jj new` で作業コピーを動かしたあと、未追跡のファイルが見えないことがあるので使わない。

## 8. Air へのインストール（新規）

NixOS が入っていない Air には `docs/install-nixos-apple-silicon.md`（14 段）、すでに NixOS が入っている Air には `docs/migrate-existing-nixos.md` を使う。以下は新規に入れる場合の要点：

1. バックアップとローカルスナップショットの削除。macOS が 27 より前であることを確認する。
2. リリース ISO（`nixos-26.11.20260723.e2587ca-apple-silicon-release-2026-07-30.iso`）を USB に書く。
3. Asahi インストーラーで macOS を縮め、`UEFI environment only` で `NixOS` を作り、permissive security にする。
4. USB から起動し、最小の `configuration.nix`（`hardware.asahi.enable`、`systemd-boot`、openssh、`trusted-users`）で `nixos-install`。Wi-Fi は NetworkManager の既定（wpa_supplicant）。ガイドは iwd を勧めるが、Air では iwd でつながらなかった（`docs/migrate-existing-nixos.md` の 4 節の 6）。
5. work の Mac で `nix build .#nixosConfigurations.air-nixos.config.system.build.toplevel --no-update-lock-file` を実行し、`nix copy --to ssh-ng://kazuhiko@<Air>` で送る。
6. Air で `sudo nixos-rebuild switch --flake .#air-nixos --no-update-lock-file`。work の Mac と同じコミットで行う。

## 9. 検証方法

- darwin：`darwin-rebuild build --flake .#test`、`#work`、`#home` を、変更の前後で実行して比較する（`nix store diff-closures`）。switch はしない。
- NixOS：`nix flake check` で評価できる範囲を確かめる。`hardware-configuration.nix` が無い間は、`air-nixos` のビルドは通らなくてよい。
- 実機で確かめる項目は設計書の 5 節とキーボード設計書の 6 節に書いた。

## 10. air-nixos-vm（UTM の VM）

`air-nixos` と同じ niri と Noctalia を、Mac の UTM の VM で試すためのホスト（FR-17 から FR-20）。見た目と操作の確認に使うもので、Asahi の実機の代わりにはならない。

### 10.1 前提

- この Mac は macOS 27.2.1、UTM は nixpkgs の 5.0.8（v5 系）で、`hosts/work/home.nix` の `home.packages` から入っている【確認済み（`sw_vers` と `/etc/profiles/per-user/isobe/bin/utm` の指す先）】。公式の配布物を入れ直す必要はない。
- v5 の QEMU バックエンドは Linux のゲストに OpenGL 4.1（Apple Core OpenGL バックエンド）と Vulkan 1.3（Venus）を渡せる【確認済み（UTM v5.0.0 のリリースノート）】。
- Linux のデスクトップを Vulkan で描画する経路は動かないと、v5.0.4 のリリースノートに書いてある。ゲストは OpenGL（VirGL）で描画する【確認済み】。このため UTM の Renderer Backend は Apple Core OpenGL にする。
- 仮想の GPU（`virtio-gpu-gl-pci`）が無いと niri が起動しないという報告がある【確認済み（niri の Discussion 2570）。この環境では未検証】。VM の設定で「Enable hardware OpenGL acceleration」を有効にする。
- Noctalia は OpenGL ES で直接描画する【確認済み（README）】。VirGL の上で動くかは【未確認】。
- v5.0.0 では macOS 26 で VM が起動しない不具合があり、回避策は Vulkan を無効にすることだった【確認済み】。macOS 27.2.1 と 5.0.8 の組み合わせでの動作は【未確認】。

### 10.2 flake

- `mkNixosSystem` に引数 `asahi ? true` を足す。`inputs.nixos-apple-silicon.nixosModules.default` は `asahi` が真のときだけ modules に入れる（`lib.optional asahi`）。`air-nixos` の modules の並びは変わらない。
- `nixosConfigurations."air-nixos-vm" = mkNixosSystem { hostname = "air-nixos-vm"; username = "kazuhiko"; asahi = false; };`

### 10.3 ファイル

```
hosts/air-nixos-vm/default.nix                 VM 固有の設定（ブートローダー、ゲストのサービス、診断ツール）
hosts/air-nixos-vm/hardware-configuration.nix  VM のディスク（ラベル決め打ち）。手で書いた固定の物
hosts/air-nixos-vm/home.nix                    hosts/air-nixos/home.nix を import するだけ
modules/nixos/desktop-host.nix                 air-nixos の default.nix から切り出した、2 ホスト共通の部分
```

- `modules/nixos/desktop-host.nix` に移すのは、`desktop-niri.nix`、`keyboard.nix`、`input-method.nix` の import、`nix.settings.experimental-features`、ロケール、NetworkManager、ユーザー（`wheel` と `video`、パッケージ）、`environment.systemPackages`、`programs.fish.enable`、`system.stateVersion`。`hardware.asahi.enable`、`hardware-configuration.nix`、ブートローダーは各ホストの `default.nix` に残す。
- 切り出しの前後で `air-nixos` の `drvPath` が同じことを、`nix eval` で確かめる。

### 10.4 niri の設定

- `modules/home-manager/niri.nix` は、`osConfig.hardware.asahi.enable or false` が偽のとき、`config/niri/config.kdl` から Asahi 専用の部分を除いた物を、検証してから配置する。除くのは、DCP の回避策（`spawn-at-startup` の `sleep 3` の行とその説明）、`apple-panel-bl` の輝度キー 2 つ、`Mod+Shift+B` の割り当てとその説明。
- 除く処理は `sed` の範囲指定で行い、除いたあとに `apple-panel-bl` が残っていればビルドを失敗させる。`config.kdl` 自体は変えない。理由：`air-nixos` の `niri-config.kdl` の入力を変えないため（`drvPath` が変わる）。
- Noctalia の設定（`programs.noctalia`）は `air-nixos` と同じ。バッテリーが無い VM でも、`battery` のウィジェットはそのまま置く（表示は Noctalia に任せる）。

### 10.5 ディスクとブート

- ディスクは 1 つで、UEFI の GPT に 2 つの区画を作る。ESP は 512 MiB の FAT32 でラベル `ESP`（`/boot`）、ルートは残り全部の ext4 でラベル `nixos`（`/`）。スワップは区画にせず、`zramSwap.enable = true;` にする。
- `hardware-configuration.nix` は手で書く。`fileSystems."/"` と `fileSystems."/boot"` は `/dev/disk/by-label/...` で指定する。VM の中で `nixos-generate-config` を実行しない。理由：ディスクの構成が固定で、ラベルだけで決まるため。生成した UUID を残すと、作り直した VM で使えなくなる。
- `imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];` で virtio の initrd モジュールを入れる。`boot.initrd.availableKernelModules` に `nvme`、`xhci_pci`、`usbhid` を足す。
- ブートローダーは `boot.loader.systemd-boot.enable = true;` と `boot.loader.efi.canTouchEfiVariables = true;`。
- ゲストのサービスは `services.qemuGuest.enable` と `services.spice-vdagentd.enable`（クリップボードと画面サイズ）。診断ツールとして `mesa-demos`（`glxinfo`）と `vulkan-tools`（`vulkaninfo`）を `environment.systemPackages` に入れる。
- ユーザー `kazuhiko` のパスワードはリポジトリに入れない。インストール後に `nixos-enter` の中で `passwd` を実行して決める。

### 10.6 インストールの流れ

1. UTM で aarch64 の Linux の VM を作り、NixOS 26.05 の minimal ISO で起動する。
2. ディスクを `parted` で分け、`mkfs` でラベルを付け、`/mnt` と `/mnt/boot` に mount する。
3. `nixos-install --flake github:muramasa64/nix-configuration#air-nixos-vm --root /mnt --no-root-passwd`（コミットが push 済みのとき）。
4. `nixos-enter --root /mnt -c 'passwd kazuhiko'`、再起動して ISO を外す。
5. 以降の更新は VM の中で `./nix-update.sh`（Linux の動作は FR-13 のとおり）。

詳しい手順と、GPU 描画の確かめ方は `~/.claude/plans/niri-vm.md` に書く。

### 10.7 検証

- `air-nixos` の `drvPath` が変更の前後で同じ（`x0xhnmb97xm5k0dc9irm1c9jbl3rr32q`）。
- `air-nixos-vm` を `nix build --no-link`（linux-builder 経由）で通す。
- darwin の 3 ホストと `air-nixos` の評価が通る。
- VM で Ghostty が起動する（10.8 節）。

### 10.8 Ghostty の描画

- Ghostty は OpenGL 4.3 以上を求める（ソースの `src/renderer/OpenGL.zig` の `MIN_VERSION_MAJOR = 4`、`MIN_VERSION_MINOR = 3`）【確認済み】。
- UTM の VM では Mesa 26.3.1 の VirGL が OpenGL 4.1（`Max core profile version: 4.1`、`OpenGL renderer string: virgl (Apple M5 Pro)`）までしか出さない【確認済み（利用者の VM での実測）】。このため、Ghostty は GPU 描画では起動しない。journal にも Ghostty のエラーは出ない。
- 環境変数 `LIBGL_ALWAYS_SOFTWARE=1`（Mesa の llvmpipe）を付けると、Ghostty は起動する【確認済み（利用者の VM での実測）】。
- Ghostty のプロセスは 1 つで全ウィンドウを受け持つ（`--gtk-single-instance=true`）。最初のプロセスが GPU 描画で起動に失敗すると、`Mod+Return` で何も開かない。最初のプロセスをどこから起動しても（niri のキー割り当て、Noctalia のランチャー、D-Bus 起動）ソフトウェア描画になる必要がある。
- 対処：`hosts/air-nixos-vm/home.nix` だけで、`programs.ghostty.package` を、`LIBGL_ALWAYS_SOFTWARE=1` を付けて起動するラッパーに替える。ラッパーは `symlinkJoin` で元のパッケージを包み、`bin/ghostty` を `makeWrapper` の物に置き換える。D-Bus のサービスファイルと systemd のユーザーユニットは、実行ファイルのパスを元のパッケージの `bin/ghostty` で持っているので、ラッパーの `bin/ghostty` に書き換える。これで、PATH、デスクトップエントリ、D-Bus 起動のどれから起動してもラッパーが使われる。`air-nixos` の Ghostty は変えない。
- Noctalia など、ほかのアプリの描画はソフトウェアにしない（`LIBGL_ALWAYS_SOFTWARE` はセッション全体には設定しない）。
- D-Bus のサービスの二重登録：パッケージの `share/dbus-1/services/com.mitchellh.ghostty.service` と、home-manager の `programs.ghostty.systemd.enable`（既定で有効）が作る `~/.local/share/dbus-1/services/` のファイルが、同じ名前（`com.mitchellh.ghostty`）を持つ。journal に `Ignoring duplicate name com.mitchellh.ghostty in service file` と出る【確認済み】。`air-nixos` と `air-nixos-vm` のどちらにも当てはまるので、`hosts/air-nixos/home.nix` で `programs.ghostty.systemd.enable = false;` にし、パッケージ側のサービスファイルだけを使う（`air-nixos-vm` は `hosts/air-nixos/home.nix` を import するので同じ）。

### 10.9 Karabiner との二重変換

- Mac の Karabiner-Elements は Dvorak への変換などを行う。UTM の VM に届くキーは Karabiner の変換後なので、VM の中の `keyboard.nix`（XKB の Dvorak と xremap）が同じ変換をもう一度かけ、入力がおかしくなる【確認済み（利用者の VM での実測）】。
- 対処：`config/karabiner/karabiner.json` の、`keyboard.nix` がまねているルールに、最前面のアプリが UTM のときは効かせない条件を追加する。条件は `{"type": "frontmost_application_unless", "bundle_identifiers": ["^com\\.utmapp\\.UTM$"]}` で、UTM の bundle identifier `com.utmapp.UTM` は `UTM.app` の `Info.plist` の `CFBundleIdentifier` で確かめた【確認済み】。VM の中では `keyboard.nix` がそのまま働く。
- 条件を足すルール（profile `Default`）：`Ctrl+H to Delete`（物理の j、`keyboard.nix` の `C-j`）、`バッククオートとチルダを割り当てる。`（`¥` と `_`）、`Change Option + J/K/L/I to Arrow Keys`、`Remap keys to use Dvorak keyboard layout`、スペースキーを Shift にする 2 つのルール（`Change spacebar to left_shift ...`）、もう 1 つの `Ctrl+H to Delete`（物理の h。`keyboard.nix` の Emacs 風 Ctrl の `C-h` と衝突するため）。
- profile `Naginata` にも対応するルール（`Ctrl+H to Delete`、`バッククオートとチルダを割り当てる。`、`Change Option + J/K/L/I to Arrow Keys`、`Remap keys to use Dvorak keyboard layout`、`Change spacebar to left_shift ...`）に同じ条件を追加する。
- 足さないルール：CapsLock の 2 つ、Microsoft Office 用の 2 つ（もともとアプリを限る）、`Ctrl+M to return`、`Ommit-Nicola-QMK ...`（外付けの専用キーボード用）、`B: 薙刀式v15 fix版`。
- 確認：darwin のビルドで生成される `karabiner.json` の中身に、条件が入っていることを確かめる。

## 11. GitHub の HTTPS 接続（work）

- `hosts/work/home.nix`：`home.packages` の `gh` を外し、`programs.gh.enable = true;` にする。`gitCredentialHelper` は既定の有効のまま。`programs.gh.hosts` は書かない。`gh` を持つホストは work だけ（`rg` で確認した）。
- `programs.gh` の `gitCredentialHelper` は、`programs.git.settings.credential."https://github.com".helper` と `"https://gist.github.com"` に `[ "" "<gh>/bin/gh auth git-credential" ]` を出す【確認済み（home-manager の `modules/programs/gh.nix`）】。先頭の空文字は、それまでに集めた helper（nix の git の system 設定 `credential.helper=osxkeychain`）を打ち消す。`gh auth setup-git` と同じ形なので、helper の並びの追加の宣言は要らない。
- `modules/home-manager/programs/git.nix`：`programs.git.settings` に `url."https://github.com/".insteadOf = [ "git@github.com:" "ssh://git@github.com/" ];` を足す。
- 検証：`darwin-rebuild build` 相当のビルドで、`~/.config/git/config` の中身（`[url "https://github.com/"]` と `[credential "https://github.com"]`）を確かめる。`switch` はしない。
- 範囲外：署名、`~/.ssh`、`github-emu`、Aurascape の TLS 検査による証明書の警告。

## 12. Aurascape の root 証明書（work）

- `config/certs/aurascape-root-r1.pem`：Aurascape Root R1（自己署名、期限 2050-10-16）を 1 件だけ置く。`/Library/Keychains/System.keychain` から `security find-certificate -c "Aurascape Root R1" -p` で書き出した。SHA-256 は `55:4C:EE:64:7D:87:4F:60:8C:5E:59:2B:DC:DD:40:FA:1F:A4:BA:AF:2A:F3:73:99:57:6A:64:58:21:71:1C:20`【確認済み】。公開の CA 証明書なので、公開リポジトリに置く。
- `hosts/work/default.nix`：`security.pki.certificateFiles` の `nscacert.pem` の下に `../../config/certs/aurascape-root-r1.pem` を足す。nix-darwin の `modules/security/pki/default.nix` が、これらを Mozilla の cacert のあとに連結して `/etc/ssl/certs/ca-certificates.crt` にする【確認済み】。
- `nix.settings.ssl-cert-file` と、デーモンの `NIX_SSL_CERT_FILE` は、どちらも `/etc/ssl/certs/ca-certificates.crt` のままにする。パスが同じで中身だけが変わるので、クライアントとデーモンの両方が直る【確認済み】。
- 足さないもの：旧 root、`keychain-trusted.pem` の直接参照（nix の束にしかない 31 件の root を失う）、Netskope の削除。
- `work` 以外（`test`、`home`、`air-nixos`、`air-nixos-vm`）に `security.pki.certificateFiles` は無い。足さない。
- 検証：`nix build .#darwinConfigurations.work.system --no-link` が通り、生成される `ca-certificates.crt` の証明書の数が、今の 119 より 1 多いことを確かめる。`switch` はしない。反映後は、`curl --cacert /etc/ssl/certs/ca-certificates.crt https://api.github.com/` が `200` を返し、`nix flake metadata github:... --refresh` に警告が出ないことを確かめる。
- 保守：Aurascape が root を入れ替えたときは、手で更新する。

## 13. コミット署名（work）

- `hosts/work/home.nix`：署名の設定は work だけに置く。`programs.git` と `programs.jujutsu` は共通モジュールだが、鍵があるのは work だけで、鍵の無いホストで `jj git push` が失敗するのを避けるため。home-manager が、共通モジュールの設定と合成する。
- 公開鍵のパスは、`config.home.homeDirectory` から `${config.home.homeDirectory}/.ssh/github_signing.pub` と組み立てる。jj の文書（SSH Signing）は `~/.ssh/...pub` も使えると書くが、git と jj の両方で `~` の展開に頼らないよう、絶対パスにする。
- git：`programs.git.signing` に `format = "ssh"`、`key = <公開鍵のパス>` を置く。`signByDefault` は書かない（既定は `null` で、書くと `commit.gpgSign` と `tag.gpgSign` が出る【確認済み：home-manager の `modules/programs/git.nix`】）。生成される gitconfig に `gpg.format = ssh` と `user.signingKey` が入り、`commit.gpgSign` が無いことを確かめる。鍵が使えないときに `git commit` が失敗するのを避けるため、署名を既定にしない。
- jj：`programs.jujutsu.settings` に `signing.backend = "ssh"`、`signing.key = <公開鍵のパス>`、`signing.behavior = "drop"`、`revsets.git-sign-on-push = "~signed() & mine()"` を足す（jj 0.47.1 の config の文書で確認した設定名。旧 `git.sign-on-push` は使わない）。作成と書き換えでは署名せず、`jj git push` のときだけ、署名していない自分のコミットに署名する。署名すると commit ID が変わる（change ID は変わらない）。
- `signing.key` が公開鍵のパスのとき、`ssh-keygen -Y sign` は秘密鍵のファイルではなく、ssh-agent に載った秘密鍵を使う。このため、鍵が ssh-agent に載っている必要がある。
- ログイン時の鍵の読み込み：`launchd.agents.ssh-add-keychain`（`hosts/work/home.nix`）で、`/usr/bin/ssh-add --apple-load-keychain -q` を `RunAtLoad` で実行する。Apple の `ssh-add` の man は、`--apple-load-keychain` を「keychain に保存したパスフレーズで、鍵を agent に足す」と説明している【確認済み】。ユーザーの launchd の環境には `SSH_AUTH_SOCK`（Apple の `com.openssh.ssh-agent` のソケット）が入っているので、エージェントはそのソケットに鍵を足す【確認済み：`launchctl getenv`】。`/usr/bin/ssh-add` は macOS 標準のものを使う（`--apple-load-keychain` は Apple の `ssh-add` の option のため、絶対パスで指定する）。
- 範囲外：鍵の生成（`ssh-keygen`）、`ssh-add --apple-use-keychain`、GitHub への公開鍵の登録、`allowedSignersFile`（署名の検証。公開鍵が決まってから、別に書く）、`~/.ssh/config`、`github-emu`。
- 検証：`nix build .#darwinConfigurations.work.system --no-link` が通り、生成される gitconfig（`gpg.format`、`user.signingkey`、`commit.gpgsign` が無いこと）、jj の `config.toml`（`[signing]`、`[revsets]`）、launchd の plist の中身が意図どおりであることを確かめる。`switch` はしない。

## 14. ghostty のパッケージ指定（darwin）

- 原因：home-manager 24e60be（`modules/programs/ghostty.nix`）は、`xdg.configFile."ghostty/config".onChange` に `lib.mkIf (cfg.package != null) "${lib.getExe cfg.package} +validate-config ..."` を入れる。`modules/home-manager/programs/ghostty.nix` は `programs.ghostty.package` を `pkgs.emptyDirectory` にしているが、これに `meta.mainProgram` が無く、今の nixpkgs の `lib.getExe` が評価で例外を出す【確認済み：`nix eval` で再現】。`lib.mkForce ""` で `onChange` を上書きしても、モジュールシステムが優先度を調べるときに `mkIf` の中身の文字列を評価するので、例外は避けられない。
- 直前の 3 コミット（HTTPS、Aurascape、SSH 署名）は関係ない。きっかけは、未コミットの `flake.lock` の更新（home-manager 8eb1f6c → 24e60be、nixpkgs 9166c1c → 9215894）である。
- `modules/home-manager/programs/ghostty.nix`：darwin の `programs.ghostty.package` を `null` にする（`lib.mkIf pkgs.stdenv.isDarwin null`）。home-manager の `package` のオプションの説明が、ghostty が使えないプラットフォームでは `null` にするよう書いている【確認済み】。`null` のとき、`getExe` を含む `onChange`、`home.packages`、`bat` と `vim` の構文、systemd、D-Bus は、すべて `cfg.package != null` で無効になる【確認済み】。
- `onChange` の `lib.mkForce ""` は変えない。Linux（`air-nixos`、`air-nixos-vm`）の `onChange` と `drvPath` を変えないため。darwin では `package` が `null` で、`mkIf` の中身の文字列が評価されなくなるので、`mkForce` が残っても例外は出ない。
- 設定ファイル（`xdg.configFile."ghostty/config"`）の中身は変わらない。
- 検証：`nix eval` で `onChange` が評価でき、`darwin-rebuild build --flake .#work` が通る。生成される `ghostty/config` が修正の前後で同じであることを確かめる。`switch` はしない。
