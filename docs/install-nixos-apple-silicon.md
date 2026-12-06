# NixOS を新しく入れる手順（MacBook Air M1、Asahi、nixos-apple-silicon）

この文書は、Air に NixOS が入っていない状態から、macOS とのデュアルブートで NixOS を新しく入れる手順（全 14 段）を残したものである。すでに NixOS が入っている Air を flake に移す場合は `migrate-existing-nixos.md` を使う。この文書の段 1 から段 10 はその場合は不要になる。

要件は `requirements.md`、仕様は `spec.md`、調査の経緯は `~/.claude/plans/m1-air-nixos-niri.md`（計画書）にある。確かさの記号は、【確認済み】出典で読んだ、【推測】根拠はあるが検証していない、【未確認】調べていない、とする。

ISO は取得済みである（2026-12-06）。

- パス：`~/Downloads/nixos-apple-silicon-release-2026-07-30/nixos-26.11.20260723.e2587ca-apple-silicon-release-2026-07-30.iso`（660127744 バイト）
- sha256：`ccc8849f87c722a59a940bd62867d97a5f7849c025e724a73e7c605804907b83`（GitHub のリリースの `digest` と一致【確認済み】。破損の検出にはなるが、配信元の改ざんは防げない）
- `apple-silicon` と付いた ISO と `aarch64-linux` と付いた ISO は、サイズも sha256 も同一のファイルである【確認済み】。

全部で 14 段。各段に「失敗したら」を付ける。

通しての原則は 3 つある。
1. パーティションの操作は、このガイドが指定するコマンドだけを使う。Disk Utility と、ディストリビューションの自動パーティショナーは使わない（先頭の iBootSystemContainer と末尾の RecoveryOSContainer を壊すと、他の Mac からの DFU 復旧が必要になる）。
2. 各段が終わったら、次へ進む前に画面の出力を確認する。
3. 出典は基本的に `docs/uefi-standalone.md`（2025-11-18 版）。<https://github.com/nix-community/nixos-apple-silicon/blob/main/docs/uefi-standalone.md> 【確認済み】。このガイドは Asahi カーネル 6.17.7 と stub macOS 13.5 でテストされており、2026-07-30 リリースのカーネルは 7.x 系なので、ガイドとの差は実機で出る可能性がある【推測】。

## 段 1：バックアップ

- Time Machine のバックアップを外付けディスクに取る。iCloud に載らないデータ（`~/repos` の未 push 分など）は個別にコピーする。
- ローカルスナップショットを消す。
  ```sh
  tmutil listlocalsnapshots /
  sudo tmutil deletelocalsnapshots <日付>
  ```
  `<日付>` は上のコマンドが表示する `com.apple.TimeMachine.<日付>.local` の日付部分。FAQ はスナップショットが原因でリサイズに失敗することがあると書いている【確認済み】。
- 失敗したら：バックアップが取れない限り先に進まない。ここは戻す操作がない段なので、止まってよい。

## 段 2：macOS の版と空き容量の確認

- 版：
  ```sh
  sw_vers
  system_profiler SPHardwareDataType | rg 'Model|Chip|Memory'
  ```
  Chip が Apple M1、機種が MacBook Air であることを確かめる。
- macOS 27 系かどうかで扱いが変わる。macOS 27 beta で、Asahi の領域がブートピッカーに出なくなった（Apple が APFS の「ブート可」フラグを見るようになったため。データは消えない）【確認済み、Phoronix 2026-06 頃の記事 <https://www.phoronix.com/news/macos-27-beta-breaks-asahi>】。
- 修正は Asahi インストーラーに入っている。「Macos 27 fixes」（`bootable` フラグを立てる変更）が 2026-06-12 にマージ済み【確認済み <https://github.com/AsahiLinux/asahi-installer/pull/428>】。ただし、macOS 27 の正式版で、この修正後のインストーラーから入れた NixOS が起動した実機報告は見つけていない【未確認】。
- 同じリポジトリには、インストーラーが EFI パーティションのフォーマットやマウントで止まる未解決の報告が 2 件ある（#449、#450、2026-10）。macOS の版が書かれておらず、27 系のせいかは分からない【未確認】。<https://github.com/AsahiLinux/asahi-installer/issues/449>
- 決定：macOS は 27 より前の版のまま進め、27 には上げない。`sw_vers` で 27 未満であることを確かめる。すでに 27 系なら、ここで止めてユーザーに知らせる（上の 2 件を読んでから進めるか、段 7 で止まった時点でインストーラーのログを残す）。自動更新も止めておく。
  ```sh
  softwareupdate --schedule off
  ```
  `softwareupdate --schedule` は一般知識で、macOS 27 系での動作は【未確認】。「システム設定」の「ソフトウェアアップデート」で自動更新を切る方法でもよい。
- 空き容量：
  ```sh
  df -h /System/Volumes/Data
  ```
  インストーラーは macOS の更新用に 38 GB を空けたままにする【確認済み、FAQ】。ガイドは「GUI 付きの NixOS 用に、macOS を現状より 20 GB 以上縮める」と書く【確認済み】。合計で 60 GB 以上は必要で、余裕を見ると 100 GB 以上【推測】。Air の SSD が 256 GB なら、macOS 側を 100 GB 前後まで縮める計算になり、かなりきつい。
- 失敗したら：容量が足りないなら、ここで止める（macOS のデータを減らす）。

## 段 3：ISO の用意

- このマシン（作業用の aarch64-darwin）では、リポジトリの `nix build .#installer-bootstrap` を直接は使えない。flake が提供するのは `aarch64-linux` と `x86_64-linux` 向けのパッケージだけだからである【確認済み、flake.nix】。darwin で作るには linux-builder が要る。
- **リリースの ISO を使う**ことを勧める。最新は `release-2026-07-30`（2026-07-30 公開）。
  - `nixos-26.11.20260723.e2587ca-apple-silicon-release-2026-07-30.iso`（約 660 MB）
  - 同じリリースに `nixos-26.11.20260723.e2587ca-aarch64-linux.iso` もある。GitHub API で見ると、2 つはサイズ（660127744 バイト）も sha256 も同一で、中身は同じファイルである【確認済み】（先に書いた「通常の aarch64 ISO」という推測は誤りだった）。どちらでもよいが、`apple-silicon` と付いた方を使う。
- ダウンロード先：<https://github.com/nix-community/nixos-apple-silicon/releases/tag/release-2026-07-30> 【確認済み】
- ガイドは、リリースの ISO はソースから作った ISO とビット単位で同じになるはずだと書いている【確認済み】。ダウンロード済み（2026-12-06）：`~/Downloads/nixos-apple-silicon-release-2026-07-30/nixos-26.11.20260723.e2587ca-apple-silicon-release-2026-07-30.iso`（660127744 バイト）。
  ```sh
  shasum -a 256 ~/Downloads/nixos-26.11.20260723.e2587ca-apple-silicon-release-2026-07-30.iso
  ```
  `sha256` は `ccc8849f87c722a59a940bd62867d97a5f7849c025e724a73e7c605804907b83`。GitHub のリリースの `digest`（API の値）と一致した【確認済み】。これは配信元と同じ GitHub が出す値なので、ダウンロードの破損は検出できるが、配信元の改ざんまでは防げない。ガイドの言う「ソースからのビルドとビット単位で同じ」の照合（`nix build .#installer-bootstrap` の結果との比較）は、linux-builder でも可能だが、今回はしていない【未確認】。USB への書き込みはまだしていない。
- USB メモリへの書き込み（512 MB 以上、中身は全部消える）。書き込み先を間違えるとほかのディスクを壊すので、`diskutil list` で `external, physical` の USB メモリだけを確かめる。
  ```sh
  diskutil list
  diskutil unmountDisk /dev/diskN
  sudo dd if=<ISO のパス> of=/dev/rdiskN bs=4m
  ```
  `N` は USB メモリの番号。macOS 標準の `dd` は `status=progress` を持たない【推測、一般知識】。進捗は Ctrl+T で見られる。ガイドは「ISO はパーティションではなくディスク本体に `dd` で書く。unetbootin 系は不可」と書いている【確認済み】。
- 失敗したら：`dd` が `Resource busy` で止まったら `diskutil unmountDisk` をやり直す。書けたか疑わしければ、もう一度書く。

## 段 4：m1n1 の版の確認（macOS 側）

- 今の macOS に Asahi を入れたことがなければ、この段は不要。入れたことがあれば、段 5 のインストーラーが m1n1 を更新する。古い m1n1（stage 1 が 1.4.13 より古い）は、macOS Sonoma 14.5 以降への更新で起動不能になった前例がある【確認済み、検索結果の要約のみ。出典 <https://discussion.fedoraproject.org/t/important-psa-update-your-m1n1-before-updating-to-macos-sonoma-14-5/117192>】。
- ガイドは、以前の UEFI 環境が古いと最新の ISO が起動しない場合があり、パーティションを作り直す必要があると書く【確認済み】。
- 失敗したら：なし（確認だけの段）。

## 段 5：Asahi インストーラーで macOS を縮める

- Terminal.app で、管理者アカウントのまま実行する。
  ```sh
  curl https://alx.sh | sh
  ```
  スクリプトを読んでから走らせたければ、`curl -o alx.sh https://alx.sh` で保存して中身を確認する。
- 選ぶもの：管理者パスワードを入力、expert mode は使わない、`r`（Resize an existing partition）。新しい macOS のサイズは、現在より 20 GB 以上小さくする。数字の 1 GB は 1,000,000,000 バイト【確認済み】。リサイズは数分かかる。この間、Mac を使わない。
- 失敗したら：
  - APFS のリサイズ失敗（`-69606` など）は、スナップショットが原因のことがある。段 1 に戻ってスナップショットを消し、macOS を再起動してやり直す。
  - 途中で電源が切れたら、macOS が起動するかをまず確かめる。起動したら `diskutil list` で状態を見てから、インストーラーを再実行する。起動しなければ、Mac を DFU 状態にして idevicerestore（段 14 の復旧）に進む。

## 段 6：UEFI 環境だけをインストール

- 続けて、`f`（Install an OS into free space）、`UEFI environment only`、名前は `NixOS`（ブートピッカーにこの名前で出る）を選ぶ。パスワードの入力を求められる。
- 終わると、最後の案内が出てシャットダウンする。
- このときインストーラーが作るもの：stub macOS（約 2.3 GB）、EFI システムパーティション（約 489 MB）。ルート用の領域は空きのまま残す。ファームウェア（Wi-Fi、カメラ、環境光センサー）も macOS から取り出して ESP に置く。ESP の `vendorfw/firmware.cpio` を、2026-07-30 のリリースから NixOS が読む【確認済み、release-notes.md】。
- 失敗したら：
  - インストーラーが途中で止まったら、`diskutil list` で stub と ESP が作られたかを見る。中途半端に作られていたら、削除手順（段 14 の Removal）で消してから段 5 に戻る。ログは `/tmp` や `installer.log` に出る（場所は【未確認】、インストーラーの終了時の表示に従う）。

## 段 7：リカバリーで permissive security にする

- 電源ボタンを長押しして起動し、ブートピッカーで新しい `NixOS` を選ぶ。案内に従い、管理者のユーザー名とパスワードを入力する。ローカルポリシーの更新に数秒かかる。
- 「custom boot object を設定する」を選び、セキュリティを permissive にし、管理者の認証を入れて再起動する。
- U-Boot が起動し、Asahi と U-Boot のロゴが出れば成功。電源ボタン長押しでシャットダウンする。再起動してしまうなら、画面が消えてからさらに数秒押し続ける【確認済み】。
- 失敗したら：
  - ブートピッカーに `NixOS` が出ない：macOS 27 系の修正が効いていない可能性がある（段 2）。macOS を選んで起動し、インストーラーを最新にして段 6 からやり直す。
  - 戻したい場合：ブートピッカーで macOS を選んで Continue。デフォルトを macOS にするなら、Option を押しながら Always Use を押す。

## 段 8：USB から NixOS のインストーラーを起動

- 本体を完全に止め、ISO を書いた USB メモリを挿す。Wi-Fi が使えるなら有線は不要。
- 電源を入れる。U-Boot が USB から自動で起動しようとする。内蔵ディスクに先にインストールしたものがあると、そちらが優先される。USB から起動するには、キーを押して自動起動を止め、`bootmenu -e` を実行し、方向キーですぐ止めて `USB 0` を選んで Enter。`USB 0` が無ければ Esc で抜け、USB を挿し直して `usb reset` のあと `bootmenu -e` をやり直す【確認済み】。
- GRUB のあとに NixOS インストーラーが起動する。`sudo su` で root になる。文字が小さければ `setfont ter-v32n`。
- 失敗したら：`/dev/disk/by-label/nixos-xx.yy-aarch64` がマウントされない場合は、USB を挿し直して 30 秒待つ。それでもだめなら、`dd` がディスク本体に書かれていたかを確認して書き直す【確認済み、ガイドの折りたたみ】。

## 段 9：パーティションを作り、最小の configuration.nix で nixos-install

```sh
sgdisk /dev/nvme0n1 -n 0:0 -s
sgdisk /dev/nvme0n1 -p
```

出力で、新しいルート用（コード 8300、末尾から 2 番目）の番号を確認する。ガイドの例では 5 番。**番号は自分の `-p` の出力で確かめる**。

```sh
mkfs.ext4 -L nixos /dev/nvme0n1p5
mount /dev/disk/by-label/nixos /mnt
mkdir -p /mnt/boot
mount /dev/disk/by-partuuid/`cat /proc/device-tree/chosen/asahi,efi-system-partition` /mnt/boot
nixos-generate-config --root /mnt
cp -r /etc/nixos/apple-silicon-support /mnt/etc/nixos/
chmod -R +w /mnt/etc/nixos/
nano /mnt/etc/nixos/configuration.nix
```

ガイドの手順どおり【確認済み】。`/mnt/etc/nixos/apple-silicon-support` のコピー元がこの ISO にまだあるかは、2026-07-30 版の ISO では確認していない【未確認】。無ければ、ガイドの更新に従って `iso-configuration` の中身を読み、下の最小構成を `imports` なしの形に直す。

最小の `configuration.nix`（追加分）：

```nix
{
  imports = [
    ./hardware-configuration.nix
    ./apple-silicon-support
  ];

  hardware.asahi.enable = true;

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = false;

  networking.hostName = "air-nixos";
  networking.networkmanager.enable = true;
  # ガイドは iwd を勧めるが、この Air（TDWN のアクセスポイント）では iwd でつながらなかった。
  # つながらなければ、この行を消す（NetworkManager の既定は wpa_supplicant）
  networking.networkmanager.wifi.backend = "iwd";

  time.timeZone = "Asia/Tokyo";

  users.users.kazuhiko = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "video" ];
    # 段 11 で work の Mac から nix copy するための公開鍵（work の Mac の ~/.ssh/*.pub）
    openssh.authorizedKeys.keys = [ "<work の Mac の公開鍵>" ];
  };

  services.openssh.enable = true;
  nix.settings.trusted-users = [ "root" "kazuhiko" ];

  environment.systemPackages = with pkgs; [ git vim ];

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
}
```

`hardware.asahi.enable` は、2026-07-30 以降は明示しないと警告が出る【確認済み】。この段のあとは、**この最小構成のまま入れる**。デスクトップ（niri）は flake に移ってから足す。理由は、最小構成だとカーネルを ISO からコピーでき、インストーラー内でカーネルをビルドせずに済むためである。ガイドは、ISO と同じ NixOS の版で、クロスコンパイルされていない ISO なら、カーネルがコピーされると書いている。そうでないとインストーラー内でカーネルをビルドすることになり、「メモリの制限で通常は不可能」とも書いている【確認済み】。

Wi-Fi は `iwctl` で接続する。
```sh
iwctl
station wlan0 scan
station wlan0 connect <SSID>
exit
systemctl restart systemd-timesyncd
nixos-install
```
最後に root パスワードを聞かれる。`nixos-install` は、失敗しても設定を直して再実行できる【確認済み】。成功したら `reboot`。

- 失敗したら：
  - 設定の文法エラー：`nano` で直して `nixos-install` を再実行する。
  - `sgdisk` のあとに番号を間違えて `mkfs` した場合：まだ ESP と macOS のコンテナには触れていないので、`sgdisk -p` で確認し、正しい番号に作り直す。
  - 全部やり直すなら、ガイドの `nixos-install --no-root-password --no-channel-copy` で、パスワードとチャンネルを変えずに再インストールできる【確認済み】。

## 段 10：初回起動の確認

- 起動すると、systemd-boot のメニューが出て NixOS が上がる。root か、作ったユーザーでログインする。
- 確認するもの：
  ```sh
  uname -r
  ls /boot/vendorfw/
  ip a
  ```
  カーネル版と、`/boot/vendorfw/firmware.cpio` があることを見る。
- 失敗したら：
  - 起動しない：電源を入れ直し、systemd-boot のメニューで前の世代を選ぶ。メニューも出ないなら、USB から入って `/mnt` に再マウントし、`nixos-install --no-root-password --no-channel-copy` を再実行する。
  - `vendorfw` が無い：macOS に戻り、`curl https://alx.sh | sh` を実行して「Rebuild vendor firmware package」を選び、終了して再起動する【確認済み】。

## 段 11：flake に移す（カーネルは work の Mac の linux-builder でビルドする）

決定：カーネルのビルドは work の Mac（M5 Pro、64 GB）で `nix.linux-builder` を使う。Air 自身はビルドしない。理由は、ISO が使った nixpkgs と flake の nixpkgs の版が違うとカーネルが別の derivation になり、キャッシュも無いため（段 9 の説明）。

### 11-1. work の Mac の nix-darwin に linux-builder を足す（実装時に `hosts/work/default.nix` へ）

nix-darwin の `nix.linux-builder` は、aarch64-darwin の上で aarch64-linux の VM（NixOS）を launchd のデーモンとして動かし、`nix.buildMachines` と `nix.distributedBuilds` を自動で設定する【確認済み <https://github.com/nix-darwin/nix-darwin/blob/master/modules/nix/linux-builder.nix>】。オプションは `enable`、`config`（VM の NixOS 設定）、`maxJobs`（既定は VM の `virtualisation.cores`）、`systems`（既定はこの VM の hostPlatform、つまり `aarch64-linux`）、`supportedFeatures`（既定は `kvm`、`benchmark`、`big-parallel`）、`ephemeral`。

**二段階で入れる。** モジュールの説明に「まずビルダーの設定を変えずに使うこと。変えると、ビルダー自身をビルドできなくなることがある」とある【確認済み】。

第 1 段（設定は既定のまま）：

```nix
# hosts/work/default.nix に追加
nix.linux-builder.enable = true;
```

適用して、ビルダーが動くことを確かめる。
```sh
sudo nix run nix-darwin --extra-experimental-features 'flakes nix-command' -- switch --flake .#work --verbose
sudo launchctl list | rg linux-builder
sudo ssh linux-builder 'uname -m'
nix build --impure --expr '(import <nixpkgs> { system = "aarch64-linux"; }).hello' --no-link
```
`ssh linux-builder` は、このモジュールが `/etc/ssh/ssh_config.d/100-linux-builder.conf` に書く設定で、ポート 31022、ユーザー `builder` に接続する【確認済み】。`uname -m` は `aarch64` と返るはず【推測】。最後の `hello` のビルドは、`<nixpkgs>` の解決方法が環境によって違うため、動かなければ `nix build nixpkgs#legacyPackages.aarch64-linux.hello` に替える【未確認】。VM のイメージは、第 1 段の switch で cache.nixos.org から取る（キャッシュにある見込み。無ければ第 1 段が通らない）。

第 2 段（カーネルをビルドできる大きさにする）：

```nix
nix.linux-builder = {
  enable = true;
  maxJobs = 4;
  config = {
    virtualisation.cores = 8;
    virtualisation.darwin-builder.memorySize = 16 * 1024; # MiB
    virtualisation.darwin-builder.diskSize = 100 * 1024;  # MiB
  };
};
```

- 値の根拠：カーネルのビルドは CPU、メモリ、ディスクを多く使う。work の Mac は 64 GB なので余裕がある。**具体的な数値は私の見積もりで、実測していない**【推測】。VM の既定値（コア数 1、メモリ 3 GiB、ディスク 20 GiB と記憶している）は、nixpkgs のマニュアルで確認していない【未確認】。`virtualisation.darwin-builder.memorySize` と `diskSize` のオプション名と単位（MiB）も、nixpkgs のソースで読み直すこと【未確認】。
- `maxJobs` は VM の `cores` 以下にする。既定は `cores` と同じなので、書かなくてもよい。
- 第 2 段の switch で VM が作り直される。ディスクの大きさを変えた場合は、`/var/lib/linux-builder` の古い qcow2 を消さないと反映されないことがある【推測】。消すなら、先に `sudo launchctl bootout system/org.nixos.linux-builder` などでデーモンを止める。launchd のラベルは `launchctl list` の出力で確かめる【未確認】。
- Netskope（work の Mac の社内プロキシ）の注意：`hosts/work/default.nix` は `nix.settings.ssl-cert-file` と `security.pki.certificateFiles` で CA を入れている【確認済み（読み取り）】。モジュールは `builders-use-substitutes = true` にするので、VM の中の Nix が cache.nixos.org を直接取りに行く。その接続が Netskope の証明書で失敗したら、`nix.settings.builders-use-substitutes = lib.mkForce false;` にして、ホストの Nix に取らせる。デーモンの環境変数 `NIX_SSL_CERT_FILE` は `environment.variables.NIX_SSL_CERT_FILE` から渡される【確認済み】。work の設定にはこの変数が無いので、Netskope で失敗したら足す候補にする【推測】。

### 11-2. work の Mac でビルドする

work の Mac に、リポジトリの同じコミットを置く。`flake.lock` は更新せずにビルドする。
```sh
nix build .#nixosConfigurations.air-nixos.config.system.build.toplevel --no-update-lock-file -L --out-link ./air-result
```
- 評価は darwin で行える。derivation の system が `aarch64-linux` なので、`nix.buildMachines` の linux-builder に回る【推測】。
- ビルドが走るのは、カーネル、U-Boot、m1n1 など、キャッシュに無いものだけ。ほかは cache.nixos.org から取る。時間は未測定【未確認】。
- 失敗したら：`-L` のログを見る。メモリ不足（`Killed`）なら第 2 段の `memorySize` を増やす。ディスク不足なら `diskSize` を増やす。

### 11-3. Air にコピーする

Air で段 9 の最小構成を動かし、`services.openssh.enable`、`authorizedKeys`、`trusted-users` が入っていること（段 9 の下書きに含めた）を確認する。work の Mac から：
```sh
nix copy --to ssh-ng://kazuhiko@<Air の IP アドレス> ./air-result
```
Air 側の `trusted-users` に `kazuhiko` が入っていれば、署名の無いパスもコピーできる【推測】。コピーが失敗するなら、Air で `nix.settings.trusted-users` を確かめる。

### 11-4. Air で switch する

Air にリポジトリを clone し、work の Mac と同じコミットを取り出して、`flake.lock` を更新せずに switch する。
```sh
sudo nixos-rebuild switch --flake ~/.config/nix-configuration#air-nixos --no-update-lock-file
```
出力のパスがすでにストアにあれば、再ビルドは起きない【推測】。work の Mac と Air でコミットや `flake.lock` が違うと、別の derivation になって Air がカーネルをビルドし始める。そのときは Ctrl+C で止め、コミットを揃える。

### 11-5. 日々の更新

`nix flake update` は work の Mac で行い、同じ手順（11-2 から 11-4）で Air に反映する。カーネルが変わる更新は work の Mac に任せ、Air は switch だけにする。

- Air 上でビルドする場合の目安：M1 Air は 8 GB か 16 GB で、カーネルのフルビルドは数時間かかる見込み。実測値は持っていない【未確認】。やるなら、`--max-jobs 1`、スワップを増やす、電源につなぐ、の 3 つを前提にする。
- 失敗したら：`sudo nixos-rebuild switch` は世代を作るだけで、前の世代は残る。起動できなくなったら、systemd-boot のメニューで前の世代を選ぶ。起動後に `sudo nixos-rebuild switch --rollback` で戻す。
- linux-builder を止めたいとき：`nix.linux-builder.enable = false;` にして switch する。無効にすると作業ディレクトリ `/var/lib/linux-builder` が消える【確認済み、モジュールの `preActivation`】。

## 段 12：Asahi のコンポーネントの更新方法を決める

- ガイドはチャンネル方式で書かれているが、このリポジトリは flake なので、`nixos-apple-silicon` を flake の input に入れ、`nix flake update` で一緒に更新する。更新のあとは再起動が要る。
- U-Boot と m1n1 は NixOS のブートローダー機構が管理する。古い世代に戻して動かないときは `/run/current-system/bin/switch-to-configuration switch` を実行して再起動する【確認済み、ガイド】。

## 段 13：macOS の更新ルールを決める

- 決定：macOS は 27 に上げない。26 系の小さな更新（26.x）は、更新の前に Asahi 側の報告を確認してから行う。更新前に `curl https://alx.sh | sh` で m1n1 を最新にしてよいかも確認する。27 に上げたくなったら、段 2 の根拠（修正後の実機報告）が取れてから、ユーザーが判断する。
- 失敗したら（更新後に NixOS が起動しない）：macOS を選んで起動し、インストーラーを再実行する。

## 段 14：元に戻す方法（全体）

- NixOS だけ消す：macOS を起動し、`diskutil list disk0` で stub、ESP、ルートを特定してから、ガイドの Removal の手順で消す【確認済み】。
  ```sh
  diskutil eraseVolume free free disk0s4     # ESP（番号は自分の出力で確認）
  diskutil eraseVolume free free disk0s5     # ルート
  diskutil apfs deleteContainer disk0s3      # stub
  diskutil apfs resizeContainer disk0s2 0    # macOS を元の大きさに戻す
  ```
  最後に「システム設定」の「起動ディスク」で macOS を選ぶ。番号は例で、macOS では識別子とパーティションの順番が一致しないとガイドが警告している。
- 起動できなくなった場合：他の Mac から DFU と `idevicerestore --latest` で復旧する。更新だけで済まなければ `--erase` で全データが消える。Apple Silicon はこの状態でも文鎮にはならない【確認済み】。
- Time Machine のバックアップが、最後の命綱になる。
