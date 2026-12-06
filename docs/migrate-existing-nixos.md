# すでに入っている NixOS を flake に移す手順（MacBook Air M1）

この文書は、Air にすでに NixOS（nixos-apple-silicon、Asahi）が入っている場合に、この flake の `nixosConfigurations.air-nixos` へ移す手順を書く。NixOS を新しく入れる手順は `install-nixos-apple-silicon.md` にあり、段 1 から段 10 はこの場合は不要になる。

要件は `requirements.md`、仕様は `spec.md`、調査の経緯は `~/.claude/plans/m1-air-nixos-niri.md`（計画書）にある。確かさの記号は、【確認済み】出典か実際の評価で確かめた、【推測】根拠はあるが検証していない、【未確認】調べていない、とする。

## 0. Air の今の状態（2026-12-06 時点、利用者から受け取った情報）

- `nixos-version`：`25.11.20251112.c5ae371`。
- `/etc/nixos` は flake ではなく、`configuration.nix`、`hardware-configuration.nix`、`apple-silicon-support/`（手でコピーした旧方式のモジュール、2025-07-30 付）。
- `configuration.nix` の要点：`systemd-boot`、`canTouchEfiVariables = false`、NetworkManager（既定の wpa_supplicant）、ユーザー `kazuhiko`（`wheel`、tree、kitty、firefox、jujutsu）、vim、wget、git、`programs.hyprland.enable = true`、`stateVersion = "25.11"`、`nix.settings.experimental-features` は設定済み。`networking.hostName` は未設定。
- この flake の `air-nixos`（コミット 6）は、この内容を `hosts/air-nixos/default.nix` と `hardware-configuration.nix`（貼られた内容そのまま）に移し、`hardware.asahi.enable = true;` と `networking.hostName = "air-nixos";` を足したもの。`stateVersion` は 25.11 のまま。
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

push していない変更は GitHub からは取れない（`origin` は `git@github.com:muramasa64/nix-configuration.git`。push はユーザーの指示を待つ）。次のいずれかにする。

- **案 A（おすすめ）**：work の Mac の Remote Login（SSH）を有効にして、Air から `tar` で取る。
  ```sh
  mkdir -p ~/.config
  ssh <work> "cd ~/.config && tar c --exclude=.jj --exclude=.git --exclude='result*' nix-configuration" | tar x -C ~/.config
  ```
  work の Mac で作ったビルドと同じ作業ツリーの内容になるので、`flake.lock` も同じ。
- 案 B：ユーザーが push した上で、Air で `git clone`（GitHub の認証が Air に要る）。
- 案 C：USB メモリにコピーして持っていく。

### 手順 5：work から Air へクロージャを送る

Air にはまだ sshd が無い（`configuration.nix` が `services.openssh` を有効にしていない）ので、**Air 側から取りに行く**。
```sh
sudo nix copy --no-check-sigs --from ssh-ng://<利用者>@<work> $(ssh <work> readlink ~/.config/nix-configuration/result-air)
```
- `sudo` で実行するので、ssh には root の鍵が使われる。Air で `sudo ssh-keygen -t ed25519` を行い、公開鍵を work の Mac の `~/.ssh/authorized_keys` に足す必要がある【推測】。
- `--no-check-sigs` は、署名の無いパスを受け入れる（work の Mac で作ったパスは署名されない）。root（trusted-user）にだけ使える。
- **代わりの方法**：Air が cache.nixos.org から取れるものは Air が自分で取るので、カーネルなど「キャッシュに無い物」だけを送ればよい。しかし、どれがキャッシュに無いかは、実際に `nixos-rebuild` を走らせないと分からない。全部送るのが確実【推測】。
- 2 回目以降は、Air の設定に sshd と `trusted-users`、`authorizedKeys` を足してから、work の Mac から `nix copy --to ssh-ng://kazuhiko@<air>` で送れる（この設定の追加は手順 9）。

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
- Hyprland が起動し、GPU で描画していること。

そのあと、2 回目以降を楽にするため、Air の設定に次を足す（この変更は work の Mac で作り、手順 3 から 7 と同じ方法で入れる）。
```nix
services.openssh.enable = true;
nix.settings.trusted-users = [ "root" username ];
users.users.${username}.openssh.authorizedKeys.keys = [ "<work の Mac の公開鍵>" ];
```
sshd を有効にすることはセキュリティ面の変更なので、利用者が決める（4 節）。

### 手順 10：`/etc/nixos` の扱い

動作を確認したら、`/etc/nixos` を `/etc/nixos.old-YYYYMMDD` に退避する（消さない）。以後、`nixos-rebuild` は `--flake` で行う。チャンネル（`nix-channel`）は使わなくなるが、削除は必須ではない。

## 3. このあとの作業（niri などへの接続）

この文書の手順は、現在の `configuration.nix` 相当の最小構成までである。niri、greetd、キーボードなどは `docs/spec.md` と計画書の 6 節のコミット 7 から 10 で足す。

## 4. 利用者が決めること

1. **Hyprland をどうするか。**
   - 選択肢（おすすめ）：最初の flake への移行では Hyprland を**残す**。移行が動いたことを確かめてから、niri を足し、niri が動いたら Hyprland を外すか、フォールバックとして残すかを決める。
   - 別の選択肢：移行と同時に niri に置き換える。失敗したときに原因が増える。
   - 別の選択肢：Hyprland を残して niri と併存させる。ログイン画面（greetd と tuigreet）で選べる。
2. **初回の反映の方法**：`nixos-rebuild boot` して再起動（おすすめ）か、`switch` か。カーネルが変わるので `boot` を勧める。
3. **Air の sshd を有効にするか**（手順 9）：有効にして work の Mac から `nix copy` で送る（おすすめ）か、毎回 Air から取りに行くか。有効にする場合の `authorizedKeys` の公開鍵を決める。
4. **work の Mac の Remote Login（SSH）を有効にするか**（手順 4 の案 A と手順 5）：一時的に有効にして、移行が終わったら切る（おすすめ）か、案 B か案 C で避けるか。
5. **home-manager を最初から有効にするか**：`mkNixosSystem` は `home-manager` の NixOS モジュールを含むので、最初の反映で `kazuhiko` の home-manager 設定（`common.nix`）も有効になる。最小にしたければ、`modules/nixos/home-manager.nix` を一時的に外す。おすすめ：そのまま有効にする（Linux でも評価できることは確認済みで、あとで有効にするほうが手間が増える）。
6. **Wi-Fi のバックエンド**：今の既定（wpa_supplicant）のままにする（おすすめ。移行では挙動を変えない）か、ガイドが勧める iwd に替えるか（WPA3 の対応が良い）。

## 5. 実機で確認すること

- `/boot/vendorfw/firmware.cpio` があるか（1.4 節）。
- 手順 6 で、Air と work の Mac の `drvPath` が一致するか。
- 新しいカーネル（7.3.7）で、Wi-Fi、音、スリープ、輝度、キーボードバックライトが動くか。
- 起動時のエラー（AVD、firmware、`systemctl --failed`）。
- Hyprland の設定ファイル（`~/.config/hypr`）が Hyprland 0.57.2 で読めるか。旧版からの設定構文の変更は調べていない【未確認】。
