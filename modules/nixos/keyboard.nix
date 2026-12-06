{ lib, inputs, username, ... }:
let
  # Karabiner rule 4. Key names are physical (QWERTY) names
  optionMoves = {
    j = "LEFT";
    k = "DOWN";
    l = "RIGHT";
    i = "UP";
    u = "HOME";
    o = "END";
  };

  # macOS-style Emacs Ctrl. Input and output are physical key names
  # (Dvorak a e f b n p are physical a d y n l r)
  emacsMoves = {
    a = "HOME";
    d = "END";
    y = "RIGHT";
    n = "LEFT";
    l = "DOWN";
    r = "UP";
  };

  prefixed = prefix: lib.mapAttrs' (key: out: lib.nameValuePair "${prefix}-${key}" out);

  # Terminals are excluded from the Emacs-style Ctrl keymap. Check app_id with `xremap --list-windows`
  terminals = [
    "/^com\\.mitchellh\\.ghostty$/"
    "/^foot$/"
    "/^Alacritty$/"
  ];
in
{
  imports = [ inputs.xremap-flake.nixosModules.default ];

  # For the TTY (and for compositors that read locale1). niri reads the same values from config.kdl
  services.xserver.xkb = {
    layout = "us";
    variant = "dvorak";
    options = "caps:none";
  };
  console.useXkbConfig = true;

  services.xremap = {
    enable = true;
    withNiri = true;
    serviceMode = "user";
    userName = username;
    config = {
      modmap = [
        {
          name = "JIS yen and underscore keys to grave (Karabiner rule 3)";
          remap = {
            YEN = "GRAVE";
            RO = "GRAVE";
          };
        }
        {
          name = "Space as Shift when held (Karabiner rule 6, no key repeat on hold)";
          remap.SPACE = {
            held = "SHIFT_L";
            alone = "SPACE";
            alone_timeout_millis = 1000;
          };
        }
      ];
      keymap = [
        {
          name = "Left Option + j k l i u o (Karabiner rule 4)";
          remap = prefixed "Alt_L" optionMoves;
        }
        {
          name = "Ctrl + physical j to Backspace (Dvorak Ctrl+H, Karabiner rule 2)";
          remap."C-j" = "BACKSPACE";
        }
        {
          name = "Emacs-style Ctrl (except terminals)";
          application.not = terminals;
          remap =
            prefixed "C" emacsMoves
            // {
              "C-h" = "DELETE"; # Dvorak Ctrl+D
              "C-v" = [ "Shift-END" "C-b" ]; # Dvorak Ctrl+K: cut to end of line (physical b is Dvorak x)
            };
        }
      ];
    };
  };

  # From the xremap-flake demo configuration; not part of the module yet
  systemd.user.services.xremap.after = [ "niri.service" ];
}
