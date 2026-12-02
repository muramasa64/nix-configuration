{ pkgs, inputs, username, ... }:
{
  imports = [
    ./homebrew.nix
  ];

  environment.systemPackages = [ pkgs.vim ];

  nixpkgs.config.allowUnfree = true;

  # Workaround for aarch64-darwin build failure (nixpkgs#507531):
  # direnv's fish integration test is killed with signal 9 on Apple Silicon,
  # caused by libarchive 3.8.6 breaking fish. Skip the fish test to allow
  # direnv to build successfully.
  nixpkgs.overlays = [
    (_final: prev: {
      direnv = prev.direnv.overrideAttrs (_old: {
        doCheck = false;
      });
    })
  ];

  nix.enable = true;
  nix.package = pkgs.nix;
  nix.nixPath = [
    "nixpkgs=${inputs.nixpkgs}"
  ];
  nix.settings = {
    experimental-features = "nix-command flakes";
    trusted-users = [ "root" username ];
  };
  # GitHub トークン（access-tokens）は nix store に入れず、root 専用ファイルから読む
  nix.extraOptions = ''
    !include /etc/nix/access-tokens.conf
  '';
  # access-tokens.conf が無い時だけ空のひな形を作る（既存の中身と権限は変えない）
  system.activationScripts.extraActivation.text = ''
    if [ ! -e /etc/nix/access-tokens.conf ]; then
      mkdir -p /etc/nix
      (
        umask 077
        printf '%s\n' '# access-tokens = github.com=<token>' > /etc/nix/access-tokens.conf
      )
      chown root:wheel /etc/nix/access-tokens.conf
      chmod 600 /etc/nix/access-tokens.conf
    fi
  '';

  # Workaround for build failed at 2026-07-06
  documentation.enable = false;
  system.tools.darwin-uninstaller.enable = false;

  system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;

  system.stateVersion = 6;
  system.primaryUser = username;

  system.defaults.NSGlobalDomain = {
    KeyRepeat = 2;
    InitialKeyRepeat = 25;
    AppleScrollerPagingBehavior = true; # スクロールバーをクリックした位置に移動する
    AppleShowScrollBars = "Always"; # スクロールバーを常に表示する
    ApplePressAndHoldEnabled = false; # キー長押しでアクセント入力する機能を無効にする
    AppleShowAllFiles = true; # Finderで隠しファイルを表示する
    AppleShowAllExtensions = true; # Finderですべての拡張子を表示する
  };

  system.defaults.finder = {
    AppleShowAllFiles = true; # Finderで隠しファイルを表示する
    AppleShowAllExtensions = true; # Finderですべての拡張子を表示する
  };

  system.defaults.trackpad = {
    Clicking = false; # Trackpadのタップでクリックを無効にする
    TrackpadThreeFingerDrag = true; # Trackpadの3本指でドラッグを有効にする
    TrackpadFourFingerVertSwipeGesture = 2; # 4本指の上下スワイプを有効にする（下: App Exposé、上: Mission Control）
    TrackpadThreeFingerVertSwipeGesture = 0; # 3本指の上下スワイプを無効にする（3本指ドラッグと排他）
  };

  system.defaults.dock = {
    autohide = true; # Dockを自動非表示をオン
    showAppExposeGestureEnabled = true; # 上下スワイプでApp Exposéを表示する
    orientation = "bottom";
    persistent-others = [
      {
        folder = { # ダウンロードフォルダの設定
          path = "/Users/${username}/Downloads";
          arrangement = "date-added";
          displayas = "stack";
          showas = "fan";
        };
      }
    ];
  };

  system.defaults.menuExtraClock.Show24Hour = true;

  system.defaults.universalaccess = {
    closeViewScrollWheelToggle = true;
    mouseDriverCursorSize = 1.5;
    reduceMotion = true;
  };

  system.defaults.CustomSystemPreferences = {
    "com.apple.Accessibility".ReduceMotionEnabled = 1;
    NSGlobalDomain = {
      NSAutoFillHeuristicControllerEnabled = 0;
    };
  };

  system.defaults.CustomUserPreferences = {
    "com.apple.finder" = {
      DesktopViewSettings = {
        GroupBy = "Kind"; # デスクトップでスタックを使用する（種類ごとにグループ化）
        IconViewSettings = {
          arrangeBy = "dateAdded";
          backgroundColorBlue = 1.0;
          backgroundColorGreen = 1.0;
          backgroundColorRed = 1.0;
          backgroundType = 0;
          gridOffsetX = 0.0;
          gridOffsetY = 0.0;
          gridSpacing = 54.0;
          iconSize = 64.0;
          labelOnBottom = true;
          showIconPreview = true;
          showItemInfo = false;
          textSize = 12.0;
          viewOptionsVersion = 1;
        };
      };
    };
    "com.apple.symbolichotkeys" = {
      AppleSymbolicHotKeys = {
        # Spotlightの検索ウィンドウを space + ctrl で開くショートカット
        "64" = {
          enabled = true;
          value = {
            type = "standard";
            parameters = [
              65535
              49     # Space (key code)
              262144 # Modifier key (ctrl)
            ];
          };
        };
        # 入力ソースの切り替えを無効化
        "60" = {
          enabled = false;
        };
        "61" = {
          enabled = false;
        };
      };
    };
    "com.apple.MobileSMS" = {
      "PlaySoundsKey" = false;
    };
  };

  security.pam.services.sudo_local.touchIdAuth = true; # sudoをパスワードではなくTouch IDで承認する

  security.pki.caCertificateBlacklist = [
    # CVE-2026-111943
    "Comodo AAA Services root"
    ##  https://hg-edge.mozilla.org/projects/nss/rev/26d38a0c3fb81e7fb2acedbaf4c42dd21dce0517
    # "emSign ECC Root CA - G3"
    ##  https://hg-edge.mozilla.org/projects/nss/rev/8159223c48ceeb1273a1915bca95a517294ab0e0
    # "emSign Root CA - C1"
    # "emSign ECC Root CA - C3"
  ];

  programs.fish.enable = true;

  fonts = {
    packages = with pkgs; [
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
      hackgen-nf-font
      source-han-sans
      udev-gothic
      udev-gothic-nf
    ];
  };
}
