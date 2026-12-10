# ユースケース

MacBook Air M1（JIS キーボード、ホスト名 `test`）に NixOS（nixos-apple-silicon）と niri を追加し、macOS とのデュアルブートで使う。この文書は、その利用場面を列挙する。要件は `requirements.md`、仕様は `spec.md` に書く。

元になった設計書は `~/.claude/plans/m1-air-nixos-niri.md`（以下「設計書」）と `~/.claude/plans/linux-keyboard-dvorak.md`（以下「キーボード設計書」）である。

## 登場人物

- **利用者**：この flake の持ち主（ユーザー名 `kazuhiko`、work の Mac では `isobe`）。
- **Air**：NixOS を入れる MacBook Air M1。macOS と NixOS を電源ボタン長押しのブートピッカーで切り替える。
- **work の Mac**：MacBook Pro（M5 Pro、64 GB）。Air のカーネルをビルドするビルダーを動かす。

## UC1：Air で macOS と NixOS を切り替えて使う

- 利用者は電源ボタンを長押ししてブートピッカーを開き、macOS か NixOS を選ぶ。
- 既定の起動先は NixOS にする。macOS に切り替えても、既存の `darwinConfigurations.test` の設定は変わらない。
- macOS は 27 より前の版のまま使い、27 には上げない。

## UC2：niri でログインしてデスクトップを使う

- Air を起動すると greetd と tuigreet のログイン画面が出る。利用者がログインすると niri のセッション（`niri-session`）が始まる。
- ターミナル（ghostty）が使える。
- バー、ランチャー、コントロールセンター、通知、スクリーンロック、壁紙は、シェルの Noctalia が1つで受け持つ。
- バーにはワークスペース、ウィンドウ名、トレイ、通知、Wi-Fi、音量、バッテリー、時計が出る。
- `Mod+D` でランチャー、`Super+Alt+L` でロックを開く。ログインから 10 分操作しないと、自動でロックされる。
- 画面を閉じてスリープするときは、スリープの前にロックされる。
- X11 のアプリは xwayland-satellite を通して動く。

## UC3：Karabiner と同じ Dvorak の操作を Linux でも使う

- 利用者は内蔵の JIS キーボードで Dvorak 配置を使う。ログイン画面のパスワード入力も Dvorak で打てる。
- スペースキーは Shift 兼用、`¥` と `_` は `` ` ``、左 Option と j k l i u o は矢印と Home、End になる。
- macOS 標準の Emacs 風 Ctrl 操作（Ctrl + A、E、F、B、N、P、D、H、K）を使う。ただし端末では素の Ctrl キーが届く。

## UC4：日本語を入力する

- 利用者は fcitx5 と Mozc で日本語を入力する。かなキーで日本語入力を有効にし、英数キーで英字に戻す。

## UC5：カーネルが変わる更新を Air で直接ビルドして反映する

- nixos-apple-silicon のカーネルには動くバイナリキャッシュが無い。カーネルが変わる更新のときは、利用者は Air で `sudo nixos-rebuild boot --flake path:.#air-nixos --no-update-lock-file --max-jobs 1 --cores 4` を実行し、再起動する。
- 数時間かかる見込みなので、電源につなぎ、スワップを足し、スリープさせない。sshd は使わない。work の Mac の linux-builder は、初回の移行（カーネルの先行ビルド）で使った。

## UC6：設定を更新する

- flake.lock の更新（`nix flake update`）は Mac だけで行う。Mac では `./nix-update.sh` が、更新、switch、パッケージ差分の表示、flake.lock の jj コミットまでを行う。Air では flake.lock を更新せず、jj のコミットもしない。Air の clone は jj（colocate）で扱い、jj は取得と作業コピーの移動にだけ使う。
- Air では、利用者が work の Mac で push した変更を、`./nix-update.sh` で反映する。スクリプトは、`jj git fetch` と `jj new main@origin`（作業コピーにローカルの変更があれば止めて知らせる）、`air-nixos` のビルド、今のシステムとのパッケージ差分の表示を行い、カーネルが変わらなければ `switch`、カーネルが変わる（または起動時にしか効かない変更がある）なら `boot` と再起動の案内をする。
- カーネルが変わる場合は、ビルドに数時間かかる旨が表示され、続行の確認が取られる。電源の接続とスリープ防止も促される（UC5）。
- cache.nixos.org に無い物（xremap など）は Air が自分でビルドする。
- niri の設定ファイル（KDL）を変えたとき、文法エラーがあれば switch の時点で失敗し、壊れた設定は有効にならない。

## UC7：失敗したときに戻す

- 起動できなくなったとき、利用者は systemd-boot のメニューで前の世代を選ぶ。
- Noctalia が Air で動かなかったとき、利用者は jj で Noctalia の変更を打ち消して `switch` し直すか、前の世代を選んで、waybar の構成に戻す（`spec.md` の 5 節）。
- NixOS をまるごと消したいとき、利用者は macOS から `diskutil` で ESP、ルート、stub を消し、macOS の領域を元の大きさに戻す。
- 最悪の場合は、他の Mac から DFU と `idevicerestore` で復旧する（全データが消える可能性がある。事前にバックアップを取る）。

## UC8：既存の macOS 構成を壊さない

- `test`、`work`、`home` の 3 ホストの `darwin-rebuild build` の結果は、NixOS 対応の追加の前後で変わらない。
- home-manager の設定は macOS と NixOS で共有し、macOS 専用の部分（Homebrew のパス、Karabiner、`mas`、Netskope の証明書）だけを分ける。

## UC9：Mac の VM で niri と Noctalia を試す

- 利用者は work の Mac の UTM（v5、QEMU バックエンド）に aarch64 の NixOS の VM を作り、`air-nixos-vm` を switch する。
- VM には `air-nixos` と同じ niri、Noctalia、キーボード、日本語入力が入る。Air の実機に入れる前に、バー、通知、ランチャー、ロック画面の見た目と動きを Mac の中で確かめられる。
- VM に Asahi 専用の設定（輝度キー、画面の電源の入れ直し）は入らない。Asahi の実機でしか確かめられないこと（輝度、サスペンド、Wi-Fi）は、この VM では確かめない。
- 描画が GPU を使えているかを、利用者が `glxinfo -B` で確かめる。
- VM の Ghostty は VM の OpenGL が 4.1 までなので、ソフトウェア描画で動く。
- UTM が最前面のときは、Mac の Karabiner が Dvorak などの変換をしない。VM の中の `keyboard.nix` だけが変換するので、キーが二重に変換されない。

## UC10：GitHub への接続を SSH から HTTPS に切り替える

- 利用者の git と jj は、GitHub に SSH（`~/.ssh/github_rsa`）で接続している。`gh` は HTTPS でログイン済みで、トークンは keychain にある。
- 利用者は `darwin-rebuild switch` のあと、各リポジトリの remote を書き換えなくても、`git@github.com:` と `ssh://git@github.com/` の remote が HTTPS で動くようにする。認証は `gh` のトークンが受け持つ。
- 取得したトークンは osxkeychain に複製しない。
- 戻すときは、`darwin-rebuild switch --rollback` か、jj でこの変更を打ち消して `switch` し直す。
- コミット署名、`~/.ssh` の整理、`github-emu` のサブモジュールは、この段階では扱わない。

## UC11：Aurascape 越しの GitHub 接続で nix の証明書の警告を出さない

- work の Mac では、会社の TLS 検査（Aurascape）が GitHub への通信を復号し、Aurascape の証明書で再発行している。
- nix の CA の束（`/etc/ssl/certs/ca-certificates.crt`）に Aurascape Root R1 が無く、nix で GitHub に接続すると `unable to get local issuer certificate (20)` の警告が出る。
- 利用者は `darwin-rebuild switch` のあと、`nix flake metadata github:...` や substitute で、証明書の警告なしに接続できるようにする。nix コマンドとデーモンのどちらも同じ束を見る。
- 戻すときは、`darwin-rebuild switch --rollback` か、jj でこの変更を打ち消して `switch` し直す。
- 旧 root（`aws-ap1.ap1.aurascape.io Aurascape Root`）、keychain への書き込み、`/etc/nix`、nix-daemon の設定は、この段階では扱わない。

## UC12：コミットに SSH 署名をつける

- 利用者の git と jj は、コミットに署名していない。GitHub では Verified にならない。
- 利用者は、新しい ed25519 鍵（`~/.ssh/github_signing`）を自分で作り、GitHub に Signing key として公開鍵を登録する。パスフレーズは keychain に保存し、管理を増やさない。
- `darwin-rebuild switch` のあと、`jj git push` のときだけ、自分のまだ署名していないコミットに署名がつく。エージェントの `jj commit` は署名を要求しないので止まらない。
- `git commit` は既定では署名しない。署名したいときだけ、`git commit -S` を使う。
- ログインのたびに、keychain の鍵が ssh-agent に載る。利用者は `ssh-add` を手で実行しない。
- 戻すときは、`darwin-rebuild switch --rollback` か、jj でこの変更を打ち消して `switch` し直す。GitHub の公開鍵は、利用者が設定画面から削除する。
- 鍵の生成と登録、`allowedSignersFile`（署名の検証）、`~/.ssh` の整理、`github-emu` は、この段階では扱わない。

## UC13：home-manager を更新しても ghostty の設定でビルドが止まらない

- Mac の 3 ホストでは、ghostty は Homebrew の cask で入れ、home-manager は設定ファイル（`~/.config/ghostty/config`）だけを管理している。
- `nix flake update` で home-manager が上がったあと、`darwin-rebuild switch` の評価が `getExe: Package empty-directory does not have the meta.mainProgram attribute` で止まった。
- 利用者は、home-manager を更新したあとも、`darwin-rebuild switch` が評価のエラーなしに通り、ghostty の設定ファイルが今までと同じ内容で配られるようにする。
- 戻すときは、jj でこの変更を打ち消す。ただし、打ち消すと上のエラーが戻る。
- ghostty を nix で入れること、設定の中身の変更、Linux（`air-nixos`、`air-nixos-vm`）の ghostty は、この段階では扱わない。
