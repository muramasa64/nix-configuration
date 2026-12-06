{ pkgs, ... }:
{
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5 = {
      waylandFrontend = true;
      addons = [ pkgs.fcitx5-mozc pkgs.fcitx5-gtk ];
      settings = {
        inputMethod = {
          "Groups/0" = {
            Name = "Default";
            "Default Layout" = "us";
            DefaultIM = "keyboard-us";
          };
          "Groups/0/Items/0".Name = "keyboard-us";
          "Groups/0/Items/1".Name = "mozc";
          GroupOrder."0" = "Default";
        };
        globalOptions = {
          # kana key: enable Mozc. Eisu key: back to the plain keyboard
          "Hotkey/ActivateKeys"."0" = "Hangul";
          "Hotkey/DeactivateKeys"."0" = "Hangul_Hanja";
        };
      };
    };
  };
}
