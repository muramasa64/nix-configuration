# 要件

`use-cases.md` のユースケースから導いた要件を書く。実現方法は `spec.md` に書く。

## 前提と制約

- 対象機は MacBook Air M1（JIS）。M1 は Asahi Linux の機能表で、Touch ID を除いて一通り対応している。
- NixOS は nixos-apple-silicon で入れる。公式の NixOS の ISO は使えない。
- nixos-apple-silicon に動くバイナリキャッシュが無い（`docs/binary-cache.md`）。カーネルは自前でビルドする必要がある。
- macOS 27 では Asahi の領域がブートピッカーに出なくなる問題があり、修正後の実機報告も取れていない。macOS は 27 に上げない。
- 既存の flake は nix-darwin と home-manager の構成で、`darwinConfigurations` が `test`、`work`、`home` の 3 つある。
- バージョン管理は jj、コミットメッセージは Conventional Commits。

## 機能要件

### 構成

- **FR-1**：flake に `nixosConfigurations.air-nixos`（`aarch64-linux`）を追加する。`darwinConfigurations` は変えない。
- **FR-2**：`nixos-apple-silicon` と `xremap-flake` を flake の input に追加し、`nixpkgs` に `follows` させる。
- **FR-3**：home-manager の設定は macOS と NixOS で共有する。macOS 専用の部分は `modules/home-manager/darwin.nix` に分け、3 つの darwin ホストが import する。
- **FR-4**：work の Mac で `nix.linux-builder` を使い、`aarch64-linux` のビルドを任せられる（初回の移行でカーネルを先行ビルドするために使った。以後の更新では必須ではない）。

### デスクトップ

- **FR-5**：niri は nixpkgs の `programs.niri` で入れる。ログインは greetd と tuigreet で、`niri-session` を起動する。
- **FR-6**：ターミナルは ghostty（aarch64 で動かなければ foot）、バーは Noctalia とする（FR-16）。ghostty の `font-size` は、Mac の 3 ホスト（`test`、`work`、`home`）では共通設定の 14 のまま、`air-nixos` だけ 12 にする（共通設定は変えず、`air-nixos` の home-manager で上書きする）。
- **FR-7**：niri の設定ファイル（KDL）は store に入れ、switch のときに `niri validate` で検証する。
- **FR-16**：バー、ランチャー、通知、スクリーンロック、壁紙、アイドル時のロックは、シェルの Noctalia に任せる。waybar、mako、fuzzel、swaylock、swayidle、swaybg は入れない。Noctalia は nixpkgs の `programs.noctalia`（NixOS）で入れ、設定は home-manager の `programs.noctalia` で TOML として store に入れる。起動は home-manager の systemd ユーザーサービスで行う。色は Tokyo-Night に揃える。バーにはワークスペース、音量、Wi-Fi、バッテリー、時計を少なくとも出す。ランチャーとロックは、niri のキー割り当てから `noctalia msg` で呼ぶ。輝度のキーと、画面の電源を入れ直す回避策（Asahi の DCP）は、Noctalia に移さず今のまま残す。
- **FR-17**：flake に `nixosConfigurations.air-nixos-vm`（`aarch64-linux`）を足す。UTM v5 の QEMU バックエンドの VM で、`air-nixos` と同じ niri と Noctalia を試すためのホストである。
- **FR-18**：`air-nixos-vm` は、Asahi 専用の部分（`hardware.asahi`、nixos-apple-silicon のモジュール、DCP の回避策、`apple-panel-bl` の輝度キー）を入れず、ほかは `air-nixos` と同じモジュールを使う。共通部分を切り出しても、`air-nixos` の `drvPath` は変わらない。
- **FR-19**：`air-nixos-vm` のディスクは UEFI の GPT に ESP（ラベル `ESP`）とルート（ラベル `nixos`）の 2 つとし、ラベルで決め打ちする。`hardware-configuration.nix` はリポジトリに固定で入れ、VM の中で生成しない。ブートローダーは systemd-boot、ゲストの設定は qemu-guest のプロファイルを使う。
- **FR-20**：UTM の入れ方、VM の作り方、NixOS のインストールから switch まで、Noctalia と GPU 描画の確かめ方を、手順書（`~/.claude/plans/niri-vm.md`）にまとめる。
- **FR-21**：`air-nixos-vm` の Ghostty は、OpenGL 4.3 が出ない VM の描画（VirGL は 4.1）に合わせて、ソフトウェア描画（`LIBGL_ALWAYS_SOFTWARE=1`）で起動する。niri のキー割り当て、Noctalia のランチャー、D-Bus 起動のどれから起動しても同じにし、`air-nixos` の `drvPath` は変えない。
- **FR-22**：Mac の Karabiner-Elements の、`keyboard.nix` がまねているルール（Dvorak、`¥` と `_`、スペースの Shift 兼用、左 Option の移動、Ctrl + H）は、最前面のアプリが UTM（`com.utmapp.UTM`）のときは効かせない。VM の中では `keyboard.nix` が働く。

### キーボードと入力

- **FR-8**：Dvorak は XKB（`us(dvorak)`、`caps:none`）で実現する。niri の KDL と、TTY 用の `services.xserver.xkb` の両方に書く。
- **FR-9**：xremap は user モードの `withNiri` で、modmap（`¥` と `_`、スペース兼 Shift）と keymap（左 Option の移動、Ctrl + H、Emacs 風 Ctrl）だけを持つ。端末は Emacs 風 Ctrl の対象から外す。
- **FR-10**：日本語入力は fcitx5 と Mozc。かなで有効、英数で無効にする。fcitx5 は niri の `spawn-at-startup` で起動する。

### 運用

- **FR-11**：Air へのインストール手順（バックアップ、macOS の版の確認、ISO、Asahi インストーラー、パーティション、最小構成の `nixos-install`、flake への移行）と、各段の戻し方を文書にする（設計書の 1 節）。
- **FR-12**：Air の sshd は flake に入れない。Air の設定は GitHub 経由で取り、Air で `nixos-rebuild` する。
- **FR-13**：`nix-update.sh` は OS で分岐する。Darwin の動作は変えない。Linux（Air）では、jj による取得（`jj git fetch` と、作業コピーが空で説明なしのときだけ `jj new main@origin`）、`air-nixos` のビルド、今のシステムとのパッケージ差分の表示、カーネルが変わらなければ `nixos-rebuild switch`、変わる（または起動時にしか効かない変更がある）なら `nixos-rebuild boot` と再起動の案内を行う。ターゲットは Linux ではホスト名（既定）か引数で指定する。
- **FR-14**：Linux では `nix-update.sh` が flake.lock を更新せず、jj のコミットもしない（jj は取得と作業コピーの移動にだけ使う）。作業コピーにローカルの変更や説明があるとき、または main@origin にないローカルのコミットがあるときは、何も動かさずに止めて知らせる。カーネルが変わる場合は、ビルドに数時間かかる旨と、電源接続、スリープ防止、スワップの注意を表示し、続行の確認を取る。ビルドには `--max-jobs 1 --cores 4` を付ける。
- **FR-15**：Air の `~/.config/nix-configuration` は jj の colocate で扱う。初回に `jj git init --colocate` と `jj bookmark track main@origin` を実行する。jj の user 設定は home-manager の `programs.jujutsu`（`modules/home-manager/programs/jj.nix`）で入る。
- **FR-23**：work の Mac で、git と jj の GitHub への接続を HTTPS に切り替える。`url."https://github.com/".insteadOf` で `git@github.com:` と `ssh://git@github.com/` を書き換える。資格情報は `gh` の OAuth（keychain のトークン）とし、git の credential helper に `gh` を使う。osxkeychain への複製は避ける。`programs.gh.hosts` は宣言しない（`gh auth login` が `hosts.yml` に書けなくなるため）。署名、ssh の設定、`github-emu` は変えない。
- **FR-24**：work の Mac で、nix の CA の束に Aurascape Root R1 を足す。証明書は `config/certs/aurascape-root-r1.pem` に 1 件だけ置き、`hosts/work/default.nix` の `security.pki.certificateFiles` に、Netskope の `nscacert.pem` と並べて加える。`nscacert.pem` と、その行は変えない。旧 root（`aws-ap1.ap1.aurascape.io Aurascape Root`）は足さない。`nix.settings.ssl-cert-file` と `NIX_SSL_CERT_FILE` のパスは変えず、束の中身だけを変える。work 以外のホストには足さない。
- **FR-25**：work の Mac で、git と jj のコミットに SSH 署名（ed25519）を設定する。鍵は `~/.ssh/github_signing`（秘密鍵）と `~/.ssh/github_signing.pub`（公開鍵）で、利用者が作って GitHub に登録する。署名は `jj git push` のときだけ行い（`signing.behavior = "drop"`、`revsets.git-sign-on-push = "~signed() & mine()"`）、git は署名を既定にしない（`commit.gpgsign` は設定しない）。ログインのたびに `ssh-add --apple-load-keychain` を launchd のエージェントで実行し、keychain の鍵を ssh-agent に載せる。設定は `hosts/work/home.nix` だけに置き、work 以外のホストには足さない。`allowedSignersFile`、`~/.ssh/config`、flake の入力は変えない。
- **FR-26**：Mac の 3 ホストで、home-manager を更新しても `programs.ghostty` の評価が通る。ghostty のパッケージは nix で入れず（Homebrew の cask のまま）、`programs.ghostty.package` を `null` にして設定ファイルだけを管理する。`pkgs.emptyDirectory` は使わない。設定の中身は変えない。Linux の ghostty は変えない。

## 非機能要件

- **NFR-1**：既存の 3 つの darwin ホストの `darwin-rebuild build` の結果は、リファクタリングの前後で同一である。
- **NFR-2**：この作業では `switch`、`nixos-rebuild`、`push` を実行しない。`sudo` を使わない。
- **NFR-3**：トークンやシークレット（`/etc/nix/access-tokens.conf` など）を読まず、リポジトリに入れない。
- **NFR-4**：カーネルが変わる更新は、sshd を使わず、Air で直接ビルドする（電源接続、スワップ、スリープ防止が前提）。カーネルが変わらない更新は、Air が GitHub から取って自分でビルドする。
- **NFR-6**：`nix-update.sh` の Darwin の処理は、Linux 対応の前後で同一である（Darwin の部分のコードを変えない）。シェルスクリプトは shellcheck が通る。
- **NFR-5**：設定の確かさ（確認済み、推測、未確認）を、設計書と `spec.md` の末尾に区別して残す。

## 要件とユースケースの対応

| 要件 | ユースケース |
|---|---|
| FR-1、FR-5、FR-6、FR-7、FR-16 | UC1、UC2、UC6、UC7 |
| FR-17、FR-18、FR-19、FR-20、FR-21、FR-22 | UC9 |
| FR-2、FR-4、NFR-4 | UC5、UC6 |
| FR-3、NFR-1 | UC8 |
| FR-8、FR-9 | UC3 |
| FR-10 | UC4 |
| FR-23 | UC10 |
| FR-24 | UC11 |
| FR-25 | UC12 |
| FR-26 | UC13 |
| FR-11 | UC1、UC7 |
