# すでに入っている NixOS を flake に移す手順（MacBook Air M1）

この文書は、Air にすでに NixOS（nixos-apple-silicon、Asahi）が入っている場合に、この flake の `nixosConfigurations.air-nixos` へ移す手順を書く。NixOS を新しく入れる手順は `install-nixos-apple-silicon.md` にあり、段 1 から段 10 はこの場合は不要になる。

要件は `requirements.md`、仕様は `spec.md`、調査の経緯は `~/.claude/plans/m1-air-nixos-niri.md`（計画書）にある。確かさの記号は、【確認済み】出典か実際の評価で確かめた、【推測】根拠はあるが検証していない、【未確認】調べていない、とする。

## 0. Air の今の状態（2026-12-06 時点、利用者から受け取った情報）

- `nixos-version`：`25.11.20251112.c5ae371`。
- `/etc/nixos` は flake ではなく、`configuration.nix`、`hardware-configuration.nix`、`apple-silicon-support/`（手でコピーした旧方式のモジュール、2025-07-30 付）。
- `configuration.nix` の要点：`systemd-boot`、`canTouchEfiVariables = false`、NetworkManager（既定の wpa_supplicant）、ユーザー `kazuhiko`（`wheel`、tree、kitty、firefox、jujutsu）、vim、wget、git、`programs.hyprland.enable = true`、`stateVersion = "25.11"`、`nix.settings.experimental-features` は設定済み。`networking.hostName` は未設定。
- この flake の `air-nixos`（コミット 6）は、この内容を `hosts/air-nixos/default.nix` と `hardware-configuration.nix`（貼られた内容そのまま）に移し、`hardware.asahi.enable = true;`、`networking.hostName = "air-nixos";`を足したもの。Wi-Fi は NetworkManager の既定（wpa_supplicant）のままで、iwd は使わない（4 節の 6）。`stateVersion` は 25.11 のまま。
- この flake の nixpkgs は `27.05.20261201`（nixos-unstable 相当）、カーネルは `linux-asahi` 7.3.7、Mesa は 26.3.1、Hyprland は 0.57.2 に評価される【確認済み（評価）】。

## 1. 版の飛びで注意すること

### 1.1 nixpkgs：25.11 から 27.05 へ

- 25.11 から、26.05 と 26.11 の 2 回のリリースをまたいで unstable（27.05）に移る。
- 評価は通る【確認済み】。最小構成の `air-nixos` は、`nix eval path:.#nixosConfigurations.air-nixos.config.system.build.toplevel.drvPath` で評価でき、警告は 1 つ（`stdenv.isDarwin` の非推奨、`ghostty.nix` 由来）だけだった。リネーム済みや削除済みのオプションのエラーは出ていない。
- 実際の挙動の差（サービスの既定値の変更など）は、評価では分からない【未確認】。初回は `nixos-rebuild boot`（1 節の手順 7）で入れ、再起動後に `systemctl --failed` を見る。
- NixOS の旧方式の initrd（scripted initrd）は削除済みで、systemd の initrd が必須になった【確認済み（`boot.initrd.systemd.enable` を読むと削除のエラーが出る）】。nixos-apple-silicon のファームウェア読み込みはこれを前提にしている。

### 1.2 stateVersion

- `system.stateVersion` は 25.11 のままにする。上げない。上げると、状態を持つサービスの既定の挙動が変わる。
- home-manager の `home.stateVersion`（`common.nix`）も 25.11 のまま。
- 25.11 から変えない理由は、この値が「最初に入れたときの版」を表すものだから（NixOS のマニュアルの一般的な説明。この文書では原文を確認していない【推測】）。

### 1.3 旧 `apple-silicon-support/` から flake の input へ

- 旧方式の `./apple-silicon-support` の import をやめる。flake の `nixos-apple-silicon` input（`nixosModules.default`）に置き換わる【確認済み】。`/etc/nixos` は、移行が済むまで消さない（戻すときの手がかりになる）。
- 現在の main の module は、`hardware.asahi.enable` を明示しないと警告を出す。この flake は `true` を明示している。
- `hardware.asahi.useExperimentalGPUDriver` と `experimentalGPUInstallMode` は 2025-08-23 のリリースで廃止された【確認済み、release-notes.md】。Air の `configuration.nix` は設定していないので影響しない。
- 旧方式（2025-07-30 付）は、独自の Mesa を持っていた。2025-08-23 以降は nixpkgs の Mesa（25.1 から asahi が標準で有効）を使う【確認済み】。再起動後に、Hyprland が GPU で描画しているかを確かめる（`glxinfo` や `vulkaninfo`、または Hyprland のログ）。
- カーネルは 6.17 系から 7.3.7 に上がる。`apple_dcp` は `appledrm` に名前が変わったが、`show_notch` を使うのは画面に切り欠きのある機種だけで、Air（切り欠きなし）は影響しない【確認済み、release-notes.md の 2026-07-30】。
- `hardware.sensor.iio.enable`（環境光センサー用の `iio-sensor-proxy`）が既定で有効になる【確認済み（評価で `true`）】。環境光センサーを使うには、後述のファームウェアの再取り出しが要る。
- 音（pipewire と asahi-audio、speakersafetyd）は `hardware.asahi.setupAsahiSound` が既定で `true`【確認済み（評価）】。これまでの `configuration.nix` は音の設定をしていない。旧方式でも有効だったかは【未確認】。移行後に pulseaudio から pipewire に変わる可能性がある。
- Apple Video Decoder 用の `hardware.asahi.avd.enable` は既定で `true`【確認済み（評価）】。VAAPI は `false`。AVD のファームウェアが ESP に無いときの挙動は【未確認】。起動時のエラーに AVD が出たら、`hardware.asahi.avd.enable = false;` を足す。

### 1.4 ファームウェア（`/boot/vendorfw/firmware.cpio`）：最大の注意点

- 現在の nixos-apple-silicon は、ESP の `vendorfw/firmware.cpio` を起動時に initrd で読み込み、`/lib/firmware/vendor` に展開する【確認済み（module の `peripheral-firmware/default.nix`）】。ファイルが無いと、そのサービスは失敗し、Wi-Fi、カメラ、環境光センサーのファームウェアが読み込まれない。起動そのものが止まるかは【未確認】（このサービスは `sysinit.target` の `wantedBy` なので、失敗しても起動は続く見込みだが、検証していない）。
- Air の ESP には `/boot/vendorfw/firmware.cpio` がある【確認済み（2026-12-06、手順 5 の (b) のとき）】。以下は、ない場合の備えとして残す。
- 旧方式のモジュールは、ESP の `asahi/` にあるファームウェアを評価時に store に取り込んでいた【推測、2025-07 当時の記憶】。Air の ESP に `vendorfw/` があるかは分からない【未確認】。
- したがって、**switch の前に ESP を確かめる**。
  ```sh
  ls -l /boot /boot/vendorfw /boot/asahi
  ```
  `/boot/vendorfw/firmware.cpio` があれば、そのまま進める。無ければ、macOS で次を行う（macOS は 27 に上げない。段 2 の方針どおり）。
  ```sh
  curl https://alx.sh | sh
  ```
  メニューで「Rebuild vendor firmware package」を選び、終わったら終了して再起動する【確認済み、release-notes.md の 2026-07-30】。
- 戻し方：Wi-Fi が使えなくなったら、有線（USB Ethernet）か macOS 側でファームウェアを作り直す。前の世代（1 節の手順 7）に戻せば、旧方式のモジュールで動く。

## 2. 既存の NixOS を flake に移す手順

登場する機械は 2 つある。**Air**（NixOS、利用者 `kazuhiko`）と **work の Mac**（linux-builder を動かす。ホスト名は `<work>` と書く）。

### 手順 1：Air の状態を控える（読み取りだけ）

Air で実行する。
```sh
nixos-version
uname -r
ls -l /boot /boot/vendorfw /boot/asahi
cat /proc/device-tree/chosen/asahi,os-fw-version
df -h /
sudo nix-env -p /nix/var/nix/profiles/system --list-generations
```
- 世代の一覧は、戻すときの手がかりになる。
- `df -h /`：カーネルと閉包で数 GB 増える【推測】。空きが 20 GB 以下なら、先に `sudo nix-collect-garbage -d` を検討する（古い世代が消えるので、戻し先が減る。やる前にユーザーに相談する）。

### 手順 2：ESP をバックアップする

`nixos-rebuild boot` は、ESP の systemd-boot に加えて、m1n1 と U-Boot も入れ替える。これらはブートの世代ごとではなく ESP に 1 つだけあるので、**古い世代に戻しても、新しい m1n1 と U-Boot が残る**【確認済み、ガイドの「U-Boot と m1n1 は NixOS のブートローダー機構が管理する。古い世代に戻して動かないときは `switch-to-configuration` を再実行」という記述】。念のため、ESP の中身をルートにコピーしておく。
```sh
sudo cp -a /boot /root/esp-backup-$(date +%Y%m%d)
sudo ls /root/esp-backup-*
```
- 戻し方：ESP の復元は、USB のインストーラー（`install-nixos-apple-silicon.md` の ISO）から起動して、`/mnt/boot` に上のバックアップを書き戻す。【推測】

### 手順 3：work の Mac で、Air が switch できる状態を作る

linux-builder が動いていること（`sudo ssh linux-builder 'nproc; free -m'`）を確かめてから、work の Mac で実行する。
```sh
cd ~/.config/nix-configuration
nix build path:.#nixosConfigurations.air-nixos.config.system.build.toplevel \
  --no-update-lock-file -L --out-link ./result-air
readlink ./result-air
```
- 実測（2026-12-06、work の Mac の linux-builder が 12 コア、メモリ 24 GiB）：カーネル `linux-asahi` 7.3.7 のビルドに 3486 秒（約 58 分）、そのあとの `toplevel` に 374 秒。`toplevel` の閉包は 7.1 GiB（Hyprland、firefox、kitty を含む）。Air のディスクの空きは、これに古い世代の分を足した量が要る。
- 最初の 1 回はカーネルのビルドで時間がかかる。カーネル `linux-asahi`（7.3.7）を単独で先にビルドしておくと、待ち時間が減る（`nix build path:.#nixosConfigurations.air-nixos.config.boot.kernelPackages.kernel`）。
- `./result-air` は `.gitignore` の `result-*` に一致するので、コミットされない。

### 手順 4：リポジトリを Air に持ってくる

決定：work の Mac で `main` を push し、Air で https により clone する。リポジトリは public なので、Air に GitHub の認証は要らない。work の Mac の Remote Login（SSH）は使わない。

work の Mac で、手順 3 のビルドと同じコミットを push してあること（`jj log -r main`）を確かめてから、Air で実行する。
```sh
mkdir -p ~/.config
git clone https://github.com/muramasa64/nix-configuration.git ~/.config/nix-configuration
cd ~/.config/nix-configuration
git log -1 --format='%H %s'
```
- Air の `configuration.nix` には `git` が入っている【確認済み（0 節）】。
- 出力のコミットが、work の Mac の `jj log -r main` と一致すること（`jj log -r main --no-graph -T 'commit_id'` の値が `git log` のハッシュと同じ）。
- clone のあと、4b 節で jj 化する。以後の `nix` のコマンドは、work の Mac と同じく `path:.` で行う（`git` 管理の flake と `path:` では store に入るファイルが違い、`drvPath` が一致しなくなることを避ける）。

### 手順 4b：clone を jj で扱えるようにする（1 回だけ）

決定（2026-12-07）：Air の clone も jj で扱う（`nix-update.sh` が jj で取得する）。
```sh
cd ~/.config/nix-configuration
git status                       # きれいなこと（未コミットの変更が無いこと）
jj git init --colocate
jj bookmark track main@origin
jj st
jj log -r '@ | @- | main | main@origin'
```
- `jj git init --colocate` は、既存の git の履歴と `origin` の追跡ブランチを取り込み、`.jj` を作る。`trunk()` が `main@origin` に設定され、`main@origin` が local の `main` と関連づけられていないというヒントが出る。
- `jj bookmark track main@origin` で `main` が `main@origin` を追跡する。実行すると、`main` が `main@origin` まで進む【確認済み（scratch の clone で実行）】。
- jj の user 設定（名前、メール、pager、editor）は、home-manager の `programs.jujutsu`（`modules/home-manager/programs/jj.nix`）が `~/.config/jj/config.toml` に入れる【確認済み（評価）】。jj は 0.47.1 で、Mac と同じ。
- 作業コピー `@` は、`main` の上の空の変更になる。Air では変更をコミットしない。
- `git pull` は使わない。取得は `jj git fetch`、移動は `jj new main@origin`。

### 手順 5：work から Air へクロージャを送る

決定：Air の sshd を一時的に有効にして、work の Mac から `nix copy --to` で送る。Air でカーネルをビルドし直さない。work の Mac の Remote Login は使わない。

Air の今の方式（`/etc/nixos`、チャンネルの nixpkgs 25.11）のまま、sshd を足すだけの変更を入れる。カーネルや m1n1 は変わらない見込み【推測】で、キャッシュにある物だけで済む。

**(a) Air の `/etc/nixos/configuration.nix` に sshd と `trusted-users` だけを足し、鍵は work の Mac から登録する**

Air の `configuration.nix` に足すのは、次の 2 項目だけである。公開鍵（`authorizedKeys`）は書かない。

```nix
services.openssh.enable = true;
nix.settings.trusted-users = [ "root" "kazuhiko" ];
```

Air で反映して、Air の IP アドレスを控える（この文書とリポジトリには書かず、`<air>` と表記する）。
```sh
sudo nixos-rebuild switch
systemctl status sshd
ip -br a
```
- `services.openssh.openFirewall` の既定は `true` で、22 番が開く【推測】。
- 反映は旧方式（チャンネルの nixpkgs 25.11）のままで、カーネルは変わらない【実際にこの手順で行い、問題はなかった（利用者の報告）】。

work の Mac から、`ssh-copy-id` で公開鍵を Air に登録する。初回だけ、Air の `kazuhiko` のパスワードで入る。
```sh
ssh-copy-id -i ~/.ssh/id_ed25519_nixos.pub kazuhiko@<air>
```
- 使った鍵：`~/.ssh/id_ed25519_nixos.pub`（ssh-ed25519。`~/.ssh/config` で NixOS の VM 用に使っている鍵）。ほかに `id_ed25519_agenix.pub`（agenix 用）、`id_krypton.pub` と `google_compute_engine.pub`（ssh-rsa）があるが、用途が違うので使わない。別の鍵を使いたければ、専用の鍵を作る（`ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_air`）。
- 初回の接続で、Air のホストキーの確認が出る。`yes` で追加する。
- 公開鍵は Air の `~/.ssh/authorized_keys` に入る。Nix の設定には入らないので、flake に移して sshd を切ったあとも、ファイルだけが残る。不要になったら、Air でその 1 行を消す。
- 公開鍵の中身は、この文書にもリポジトリにも書かない（コメント欄に個人情報が入ることがある）。秘密鍵（`.pub` の付かないファイル）は読まない。
- 戻し方：`/etc/nixos/configuration.nix` の 2 項目を消して `sudo nixos-rebuild switch`。または、`sudo nixos-rebuild switch --rollback`。

**(b) work の Mac から送る**

手順 3 で作った `toplevel`（`origin/main` と同じ内容）を送る。work の Mac で実行する。
```sh
cd ~/.config/nix-configuration
export NIX_SSHOPTS='-i /Users/<利用者>/.ssh/id_ed25519_nixos -o BatchMode=yes -o ServerAliveInterval=15 -o Compression=no -c aes128-gcm@openssh.com'
nix copy --no-check-sigs --to ssh-ng://kazuhiko@<air> $(readlink ./result-air)
```
- `NIX_SSHOPTS` の鍵は絶対パスで書く（`~` が展開されるかは確かめていない）。
- **`--no-check-sigs` が要る。** `trusted-users` に入っているだけでは、署名の無いパスは受け取られない（`error: cannot add path ... because it lacks a signature by a trusted key`）。work の Mac で作ったパスは署名されていない。`--no-check-sigs` は trusted-user にだけ使える。
- **暗号を `aes128-gcm@openssh.com` にする。** 既定の暗号のままだと、途中で `message authentication code incorrect` となって ssh が切れた（実測、2 回目の試行）。原因（Wi-Fi の不安定さか、暗号と相性の悪い経路か）は切り分けていない【未確認】。切れても、`nix copy` は送り済みのパスを飛ばして続きから再開する。
- 実測（2026-12-06、work の Mac から Air へ、同じ LAN、Air は Wi-Fi）：閉包は 1330 パス（Air の `nix path-info -r` の数）、`toplevel` は 7.1 GiB。署名エラーで止まるまでに 166 秒（送れたのは先に通った一部）、MAC エラーで切れるまでに 72 秒、そのあと `aes128-gcm` で最後まで送るのに 123 秒。
- 送ったあと、Air で確かめる。
  ```sh
  T=<toplevel のストアパス>
  ls -d $T
  ls -d /nix/store/*-linux-asahi-7.3.7
  nix path-info $T && nix-store --verify-path $T
  nix path-info -r $T | wc -l
  ```
  実測では、`toplevel` が存在し、`linux-asahi-7.3.7`、`linux-asahi-7.3.7-modules`、initrd が見え、`nix-store --verify-path` が通った。
- Air の `/boot/vendorfw/firmware.cpio` があることも、この時点で確かめた（`ls /boot/vendorfw` に `firmware.cpio`、`firmware.tar`、`manifest.txt`）。1.4 節の心配は要らない。

**(c) Air で、clone した flake から `nixos-rebuild boot`**

手順 6 から手順 7 に進む。手順 6 の `drvPath` が work の Mac と一致していれば、閉包は送ってあるので、再ビルドは起きない【推測】。

**(d) 移行後の sshd の扱い**

決定 B：sshd は flake に入れない。flake の設定を `boot` で入れた時点で、`/etc/nixos` の sshd の設定は使われなくなり、sshd は止まる。以後の更新は 6 節の手順で行う。カーネルが変わる更新も、sshd を使わずに Air で直接ビルドする（6.4 節）。この手順 5 の (a) から (b) は、初回の移行のために 1 度だけ使った方法で、移行後はもう使わない。

- 代わりの方法（Air から取りに行く）：work の Mac の Remote Login を有効にして、Air の root から `nix copy --no-check-sigs --from ssh-ng://<利用者>@<work>` で取る。決定で使わないことにしたので、ここでは詳細を書かない。

### 手順 6：Air で `/etc/nixos` を触らずに、flake を評価して確かめる

```sh
cd ~/.config/nix-configuration
nix eval --raw path:.#nixosConfigurations.air-nixos.config.system.build.toplevel.drvPath
```
- work の Mac でも同じコマンドを実行し、出力の `.drv` のパスが一致すること。違うなら、リポジトリの内容か `flake.lock` が work の Mac と違う。

### 手順 7：`nixos-rebuild boot` で次回の起動に設定し、再起動する

```sh
cd ~/.config/nix-configuration
sudo nixos-rebuild boot --flake path:.#air-nixos --no-update-lock-file
sudo reboot
```
- `switch` ではなく `boot` にする理由は、カーネルが 6.17 系から 7.3.7 に変わるため。動いているカーネルのまま `switch` すると、モジュールが読み込めなくなる可能性がある【推測】。`boot` は次の起動から有効になる。
- `nixos-rebuild` は ESP の m1n1 と U-Boot も入れる。
- 起動が失敗したときの戻し方：systemd-boot のメニューで**前の世代**を選ぶ（メニューが出ないときは、起動中にキーを押し続ける）。前の世代が動かなければ、手順 8。

### 手順 8：失敗したら前の世代に戻す

1. 起動できるとき：
   ```sh
   sudo nixos-rebuild switch --rollback
   sudo /run/current-system/bin/switch-to-configuration boot
   sudo reboot
   ```
   最後の 2 行は、ESP の m1n1 と U-Boot を、その世代のものに入れ直す【確認済み、ガイド】。
2. systemd-boot のメニューまでは出るとき：前の世代を選んで起動し、上の 1 を行う。
3. ブートローダーにも届かないとき：`install-nixos-apple-silicon.md` の ISO を USB に書き、U-Boot から USB で起動して、`/mnt` に再マウントしてから `nixos-enter` で入り、手順 2 のバックアップを書き戻すか、`nixos-install --no-root-password --no-channel-copy` を使う【確認済み、ガイドの Rescue】。
4. それでも起動できないとき：電源ボタンの長押しで macOS を選んで起動する。NixOS の領域は macOS から消せる（`install-nixos-apple-silicon.md` の段 14）。

### 手順 9：起動後の確認と、2 回目以降の送り方の整備

再起動したら、Air で確かめる。
```sh
uname -r
systemctl --failed
ls /lib/firmware/vendor | head
nmcli device status
journalctl -b -p warning --no-pager | head -50
```
- `uname -r` が `7.3.7` 系になっていること。
- `systemctl --failed` が空であること。
- Wi-Fi がつながり、`/lib/firmware/vendor` にファームウェアがあること。
- niri が起動し、GPU で描画していること。

そのあとの更新の方法は、6 節に書いた（sshd は flake に入れない）。

### 手順 10：`/etc/nixos` の扱い

決定（2026-12-07）：動作を確認したら、Air で `/etc/nixos` を退避する。消さない。
```sh
sudo mv /etc/nixos /etc/nixos.old
```
- 退避先は `/etc/nixos.old`（日付は付けない）。中身（旧方式の `configuration.nix`、`hardware-configuration.nix`、`apple-silicon-support/`）は、戻すときの手がかりとして残る。
- **以後の `nixos-rebuild` には、必ず `--flake` を付ける。** 付け忘れると、`nixos-rebuild` は `/etc/nixos/configuration.nix` を探し、見つからずにエラーになる（メッセージは `file 'nixos-config' was not found in the Nix search path` のような内容と思われる【推測。実機では未確認】）。エラーで止まるだけで、システムは変わらない。誤って旧方式のまま通ってしまうことを、この退避で防いでいる。
  ```sh
  sudo nixos-rebuild switch --flake path:. --no-update-lock-file     # カーネルが変わらない更新（6.1 節）
  sudo nixos-rebuild boot --flake path:.#air-nixos --no-update-lock-file --max-jobs 1 --cores 4   # カーネルが変わる更新（6.4 節）
  ```
  `path:.` はリポジトリ（`~/.config/nix-configuration`）の中で実行する。`--flake` の `#air-nixos` は、ホスト名が `air-nixos` と一致していれば省ける（`networking.hostName = "air-nixos"`）。
- 旧方式に戻したいときは、`sudo mv /etc/nixos.old /etc/nixos` で戻し、旧世代（世代 7 など）を systemd-boot のメニューで選んで起動する（手順 8）。旧世代の起動だけなら、`/etc/nixos` は要らない。
- チャンネル（`nix-channel`）は使わなくなる。削除は必須ではない。

## 3. このあとの作業（niri などへの接続）

この文書の手順 1 から 10 は、現在の `configuration.nix` 相当の最小構成までである。niri、greetd、キーボード、入力メソッドは、コミット 8 と 9 で `air-nixos` に足した（2026-12-07。内容は `docs/spec.md` の 5 節と 6 節）。反映の手順と、Air が自分でビルドする物は 6 節に書いた。

## 4. 利用者が決めること

決定済み 7 件（2026-12-06、2026-12-07。6 は 2026-12-07 に変更）。未決はない。

決定済み：

1. **Hyprland**：決定 A（2026-12-06）は、移行時は Hyprland を残す、だった。niri が動いたので、2026-12-07 に決定を変更して Hyprland を外した。`air-nixos` から `programs.hyprland` と、Hyprland 用に入れていた `kitty` を外し、greetd と tuigreet は `--cmd niri-session` だけにした。`~/.config/hypr` は Air の home に残るが、flake は管理しない。元に戻すときは `programs.hyprland.enable = true;` を足す。
2. **初回の反映の方法**：決定 A。`nixos-rebuild boot` して再起動する。カーネルが変わるため。
3. **クロージャの渡し方**：決定。Air の sshd を一時的に有効にして（手順 5 の (a)）、work の Mac から `nix copy --to ssh-ng://kazuhiko@<air>` で送る。
4. **リポジトリを Air に持ってくる方法**：決定 B。push して、Air で https により clone する（手順 4）。work の Mac の Remote Login は使わない。

5. **home-manager**：決定 A。最初の反映から有効にする。`mkNixosSystem` が `home-manager` の NixOS モジュールを含み、`kazuhiko` の home-manager 設定（`common.nix`）が有効になることを評価で確かめた【確認済み】（ユーザーは `kazuhiko` の 1 人、`home.homeDirectory` は `/home/kazuhiko`、`home.stateVersion` は 25.11、パッケージは 43 個）。
6. **Wi-Fi のバックエンド**：決定 A（2026-12-07 に B から変更）。NetworkManager の既定の wpa_supplicant のままにする。`hosts/air-nixos/default.nix` に Wi-Fi のバックエンドの指定は書かない。

  経緯：2026-12-06 の決定 B では、nixos-apple-silicon のガイドが iwd を勧める（Broadcom では wpa_supplicant が WPA3 に対応しないため）ので、`networking.networkmanager.wifi.backend = "iwd";` を入れた。Air で試したところ、iwd ではつながらなかった。
  - 症状：アクセスポイント（TDWN）の 4 つの BSS のすべてで、iwd のログに `connect-failed status 1`、NetworkManager に `net.connman.iwd.Failed Operation failed` が出た。`nmcli device wifi connect <SSID> --ask` と `iwctl station wlan0 connect <SSID>` の両方で失敗し、パスワードは画面で確認済みだった。
  - 原因は分かっていない【未確認】。iwd と、この Air の Wi-Fi チップ（Broadcom の brcmfmac）、またはこのアクセスポイントとの相性が疑われる。カーネル 7.3.7 の brcmfmac やファームウェアの問題である可能性もあり、その場合は wpa_supplicant でもつながらない。
  - 対応：iwd の指定を外し、wpa_supplicant に戻した。旧方式の世代（`/etc/nixos`、25.11、wpa_supplicant）では、同じアクセスポイントにつながっていた（利用者の報告）。
  - 戻したあとも、新しいカーネルで wpa_supplicant がつながるかは、実機で確かめる【未確認】。つながらなければ、有線（USB Ethernet）かテザリングで回線を確保し、旧世代で起動して調べる。

7. **移行後に sshd を残すか**：決定 B。flake に入れない（`hosts/air-nixos/default.nix` に `services.openssh` を書かない）。Air の設定は GitHub 経由で取り、Air で `nixos-rebuild` する。カーネルが変わる更新も、sshd を使わず Air で直接ビルドする（2026-12-07 の追加の決定。`air-nixos-ssh` のような別構成は作らない。6.4 節）。

## 5. 実機で確認すること

- `/boot/vendorfw/firmware.cpio` があるか（1.4 節）。
- 手順 6 で、Air と work の Mac の `drvPath` が一致するか。
- 新しいカーネル（7.3.7）で、Wi-Fi、音、スリープ、輝度、キーボードバックライトが動くか。
- 起動時のエラー（AVD、firmware、`systemctl --failed`）。
- niri とキーボードの追加（6.2 節）のあとで確かめること：
  - ログイン画面（tuigreet）から niri に入れること。
  - niri が起動すること。黒画面なら `config/niri/config.kdl` の `debug { render-drm-device "/dev/dri/renderD128" }`（番号は `ls -l /dev/dri/`）を試す。
  - Noctalia（バー、通知、壁紙）、ghostty（`Mod+Return`）、Noctalia のランチャー（`Mod+D`）が動くこと。ghostty が動かなければ foot に替える。
  - xremap：`systemctl --user status xremap` と `journalctl --user -u xremap`、`systemctl --user show-environment | rg NIRI_SOCKET`。左 Option + j k l i u o、Ctrl + H（Backspace）、スペース兼 Shift、`¥` と `_`、Emacs 風 Ctrl が効くこと。端末で素の Ctrl キーが届くこと（`xremap --list-windows` で app_id を確かめる）。
  - Dvorak が、ログイン画面、TTY（`console.useXkbConfig`）、niri のすべてで効いていること。`Hangul` と `Hangul_Hanja` のキーシム名は `wev` で確かめる。
  - fcitx5 と Mozc で、GTK、Qt、Electron、Chromium の各アプリに入力できること。かなで有効、英数で無効になること。
  - 輝度とキーボードバックライトのキー（`brightnessctl`、`video` グループ）、音量キー（`wpctl`）、スクリーンロック（`Super+Alt+L`）、polkit の認証画面。
- 既知の問題：起動後に輝度が変わらない（AsahiLinux/linux#499）。
  - 症状：`apple-panel-bl`（`max_brightness` 420）に値を書くと sysfs の `brightness` は追従し、`brightnessctl` も終了コード 0 だが、画面は 0 のときだけ暗くなり、0 より大きければどの値でも同じ明るさになる（2 段階）。niri の輝度キーも、最初の 1 回だけ効いて、以後は変わらないように見える。
  - 切り分けの経緯（2026-12-07、実機）：`strace` で、キー 1 回ごとに `brightnessctl -q -d apple-panel-bl set 5%+` が execve され、終了コード 0 だった。`niri msg action spawn -- brightnessctl set 5%+` を 3 回実行すると毎回値が変わった（315、336、357）。`wev` では輝度キーが niri に毎回消費された。xremap を止めても同じだった。つまり niri、spawn、brightnessctl、権限、環境は原因ではなく、DCP（appledrm、カーネル 7.3.7）が輝度を画面に反映していない。
  - 該当する issue：<https://github.com/AsahiLinux/linux/issues/499>（open、M1 Air 2020 と nixos-apple-silicon の報告、7.0.8 以降。修正の PR は見当たらない）。2024-12 の #348 も同じ M1 Air で同症状だったが、原因不明のまま再現しなくなって close されている。
  - 回避策：DCP の電源サイクルで直る。suspend と resume、または DPMS の off と on（`niri msg action power-off-monitors; sleep 2; niri msg action power-on-monitors`）。Air の niri では、手で実行して輝度キーが段階的に変わるようになった【確認済み（実機）】。
  - 実装：`config/niri/config.kdl` の `spawn-at-startup` で、起動の 3 秒後に画面を 2 秒間 DPMS で切って戻す。ログイン直後に画面が約 2 秒黒くなる。手で同じことをやり直す bind は `Mod+Shift+B`（Dvorak の B）。`sleep 3` は、niri が最初のモード設定と描画を終えるのを待つため。`sleep 2` は、DCP が実際に電源を落とすだけの長さを確保するため（手動で 2 秒で効いた）。
  - 起動直後に確実に効くかは、再ログインと再起動で確かめる【未確認】。効かなければ、`sleep` を延ばす。それでも効かなければ、suspend と resume を使う。
  - 修正が上流に入ったら、この回避策（`spawn-at-startup` と `Mod+Shift+B`）を外す。

## 6. 移行後の更新

移行（`air-nixos` の初回の反映）が済んだあとの更新の手順。sshd は flake に入れない。

### 6.0 旧世代（`/etc/nixos`、25.11）で起動した Air から flake の世代を入れる

Wi-Fi の問題などで、Air が旧世代（`/etc/nixos`、25.11、wpa_supplicant）で起動しているときの手順。ネットワークにつないでから、次を実行する。
```sh
cd ~/.config/nix-configuration
jj git fetch && jj new main@origin     # jj 化していなければ git pull --ff-only
jj log -r @- --no-graph -T 'commit_id.short() ++ " " ++ description.first_line()'
sudo nixos-rebuild boot --flake path:.#air-nixos --no-update-lock-file --max-jobs 1 --cores 4
sudo reboot
```
問題がないことを、work の Mac で確かめた（2026-12-07）。
- 旧世代の Nix（nixpkgs `c5ae371`、25.11.20251112）は **2.31.2**【確認済み】。work の Mac で同じ Nix 2.31.2 を使って、`air-nixos` の `toplevel` の `drvPath` を評価したところ、新しい Nix（2.35.6）で評価した結果と**同じ**だった【確認済み】。つまり、旧世代の Nix で 27.05 の flake を評価できる。ビルド自体は旧世代の nix-daemon が行う。評価が同じ derivation になることは確かめたが、旧世代の daemon でビルドが通ることは、この Mac では実行していない【未確認】。同じ旧世代の Nix で、初回の移行（世代の作成）が成功した実績がある（利用者の報告）。
- `boot` で入れてよい。カーネルが 6.17 系から 7.3.7 に変わる（旧世代は旧カーネル）ので、`switch` ではなく `boot` にして再起動する。ESP の m1n1 と U-Boot は、旧世代で起動できた実績があり、新しい世代の物で上書きされても起動できることも、初回の移行で確かめられている（旧世代から新世代、新世代から旧世代のどちらの向きでも起動した）。
- カーネル（`/nix/store/7kyzz7ib…-linux-asahi-7.3.7`）は Air に送ってあるので、再ビルドは起きない。xremap などは Air が自分でビルドする（6.2 節）。ガベージコレクションをしていれば、送った物が消えている可能性がある。そのときは `nix-collect-garbage` の実行履歴を確かめ、消えていたら work の Mac から送り直す（6.4 節）。

### 6.0 更新スクリプト（`nix-update.sh`）

Air では、次のコマンドで更新できる。flake.lock は更新しない（Mac で更新して push する）。jj でコミットはしない（jj は取得と作業コピーの移動にだけ使う）。初回に 4b 節の jj 化が要る。
```sh
cd ~/.config/nix-configuration
./nix-update.sh            # ターゲットはホスト名（air-nixos）。別の構成は引数で
```
スクリプトは、jj での取得（`jj git fetch` のあと、`@-` が `main@origin` でなければ `jj new main@origin`。作業コピーに変更や説明がある、または `main@origin` にないローカルのコミットがあるときは、何も動かさずに止める）、新しい構成のカーネルが今と同じかの判定、ビルド、パッケージ差分の表示、そして `switch` か `boot` の実行までを行う。カーネルが変わる場合は、ビルドに数時間かかる旨が表示され、続行の確認を取られる（電源接続、スリープ防止、スワップの注意も表示される）。`boot` で入れたときは、再起動を案内して終わる。以下の 6.1 節から 6.4 節は、スクリプトが中で行っていることの説明である。

### 6.1 カーネルが変わらない更新（設定の変更など）

work の Mac で変更を push する。Air で次を実行する。
```sh
cd ~/.config/nix-configuration
jj git fetch && jj new main@origin
sudo nixos-rebuild switch --flake path:. --no-update-lock-file
```
- カーネル（`/run/current-system/kernel`）が変わらないことを、先に確かめる（6.3 節）。変わらなければ `switch` でよい。起動時にしか効かない変更（ブートローダー、initrd、カーネルのパラメーターなど）を含むときは、`boot` にして再起動する。
- cache.nixos.org に無い物は、Air が自分でビルドする（6.2 節）。

### 6.2 niri とキーボードの追加（2026-12-07）で、Air が自分でビルドする物

`origin/main` の「niri、greetd、waybar など」と「Dvorak の XKB、xremap、fcitx5」を入れる更新（Air の現在の世代は、手順 5 で送った `toplevel` `idl15r67f29a…`）を対象に、work の Mac で調べた。

- 比較の方法：新しい `toplevel` の閉包から、Air の現在の閉包にある物を除いた 241 パスのうち、cache.nixos.org の `narinfo` が 404 のもの（`curl -I`）が 66 パス。残りの 175 パスは Air が cache.nixos.org から取る（ダウンロードは合計で数百 MB の見込み【推測】）。
- 66 パスの中身：ほとんどは設定ファイルやユニットの組み立て（`etc`、`system-units`、`user-units`、`unit-*.service`、`greetd.toml`、`niri-config.kdl`、`config.yml`、`waybar-config.json`、`home-manager-files`、`home-manager-path`、`home-manager-generation`、`system-path`、`fontconfig-*`、`hwdb.bin`、`udev-rules`、`pam.d` など）で、1 つあたり数秒から数十秒【推測】。次の 3 つは別扱いにする。
  - **`xremap-0.15.20`**：Rust のビルド（テスト付き）。ビルド専用の `xremap-deps-0.15.20`（crane の依存のビルド）と、crates.io から取る 185 個の `cargo-package-*` も、Air が自分で取ってビルドする。Air にネットワークが要る。
  - **`initrd-linux-asahi-7.3.7`**：`console.useXkbConfig` でキーマップが initrd に入るため、作り直す。カーネル本体のビルドではなく、cpio の組み立てと圧縮。
  - **`fcitx5-with-addons-5.1.23`**：fcitx5 と Mozc、gtk のアドオンを束ねるだけで、ビルドは軽い。
- 見込み時間：work の Mac の linux-builder（12 コア、24 GiB）で、`toplevel` の全体が 201 秒だった（`xremap` とそのテストを含む）。M1 の Air は、これよりかなり遅いはずで、10 分から 20 分前後と見ている【推測。実測ではない】。メモリは 8 GB なので、`--max-jobs 1 --cores 4` を付けると安全【推測】。
  ```sh
  sudo nixos-rebuild switch --flake path:. --no-update-lock-file --max-jobs 1 --cores 4
  ```
- カーネルは変わらない（6.3 節）。したがって、この更新は 6.1 節の手順（`jj git fetch` と `nixos-rebuild`）でよく、sshd も `nix copy` も要らない。起動時にしか効かない変更（initrd のキーマップ）を含むので、`boot` にして再起動するほうが確実。

### 6.3 カーネルが変わらないことの確認

work の Mac と Air の両方で、カーネルの store path を比べる。
```sh
# work の Mac（flake の内容）
nix eval --raw path:.#nixosConfigurations.air-nixos.config.boot.kernelPackages.kernel.outPath
# Air（今動いているカーネル）
readlink /run/current-system/kernel
```
2026-12-07 時点の実測：どちらも `/nix/store/7kyzz7ibgq3gnr97hvf9pkdik2hv9vq5-linux-asahi-7.3.7`（`Image` の親ディレクトリ）で一致した。niri とキーボードの追加の前後で、カーネルは変わっていない。

### 6.4 カーネルが変わる更新（Air で直接ビルドする）

決定（2026-12-07）：`nix flake update` など、カーネルの store path が変わる更新は、sshd を使わず、Air で直接ビルドして入れる。`air-nixos-ssh` のような別構成は作らない。work の Mac の linux-builder で先にビルドして送る方法は使わない。

```sh
cd ~/.config/nix-configuration
jj git fetch && jj new main@origin
sudo nixos-rebuild boot --flake path:.#air-nixos --no-update-lock-file --max-jobs 1 --cores 4
sudo reboot
```

- カーネルのビルドには、数時間かかる見込みである【推測】。work の Mac の linux-builder（12 コア、24 GiB）で、カーネル `linux-asahi` 7.3.7 のビルドに 3486 秒（約 58 分）かかった。Air は M1 の 8 コア（高性能 4、高効率 4）で、メモリは 8 GB（`free -m` で 7504 MB）。`--cores 4` では、コア数もメモリも少ないぶん、数倍の時間がかかるとみている。実測値は取っていない【未確認】。
- 電源アダプターにつなぐ。バッテリーで始めない。
- メモリとスワップに注意する。Air のメモリは 8 GB で、カーネルのビルドには Rust のコンパイルが含まれる。メモリ不足で `Killed` となるのを避けるため、ビルドの前にスワップを足しておく。
  ```sh
  free -m
  swapon --show
  sudo fallocate -l 16G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile
  ```
  ビルドが終わったら外す（`sudo swapoff /swapfile && sudo rm /swapfile`）。恒久的に持つなら `swapDevices` か `zramSwap.enable = true;` を flake に足す（まだ入れていない。必要になったら利用者が決める）。
- ビルド中にスリープさせない。蓋を閉じると suspend するので、閉じない。端末を閉じても止まらないように、`tmux` などの中で実行するか、`systemd-inhibit` を付ける。
  ```sh
  systemd-inhibit --what=sleep:idle --who=nixos-rebuild --why='kernel build' \
    sudo nixos-rebuild boot --flake path:.#air-nixos --no-update-lock-file --max-jobs 1 --cores 4
  ```
  `tmux` は入っていないので、使うなら `nix run nixpkgs#tmux` で起動する。
- `--cores` はメモリに余裕があれば 8 まで上げられる。カーネルのビルドは 1 つの derivation で、コア数にほぼ比例して速くなる。ただし、メモリ不足で落ちる危険も上がる。
- ビルドが途中で止まっても、`nix` は完成した derivation を残すので、同じコマンドを再実行すれば続きから再開する。
- 起動できなくなったら、systemd-boot のメニューで前の世代を選ぶ（手順 8）。
- カーネルが変わるかどうかは、6.3 節の方法で、ビルドの前に確かめられる。変わらなければ、この手順は不要で、6.1 節でよい。
