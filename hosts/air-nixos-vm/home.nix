{ lib, pkgs, ... }:
let
  ghostty = pkgs.ghostty;

  # Ghostty needs OpenGL 4.3 but the UTM VirGL gives 4.1, so it has to render in software.
  # The D-Bus service file and the systemd unit hold the path of the original bin/ghostty; they are rewritten to the wrapper,
  # so that it makes no difference how the first Ghostty process is started (niri key, Noctalia launcher, D-Bus activation).
  ghosttySoftwareGl = pkgs.symlinkJoin {
    name = "${ghostty.name}-software-gl";
    paths = [ ghostty ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    meta.mainProgram = "ghostty";
    postBuild = ''
      rm $out/bin/ghostty
      makeWrapper ${ghostty}/bin/ghostty $out/bin/ghostty --set LIBGL_ALWAYS_SOFTWARE 1
      for f in share/dbus-1/services/com.mitchellh.ghostty.service \
               share/systemd/user/app-com.mitchellh.ghostty.service \
               lib/systemd/user/app-com.mitchellh.ghostty.service; do
        # lib/systemd/user and share/systemd/user can be the same directory
        if [ -L $out/$f ]; then
          cp --remove-destination "$(readlink -f $out/$f)" $out/$f
          chmod u+w $out/$f
        fi
        if grep -q ${ghostty}/bin/ghostty $out/$f; then
          substituteInPlace $out/$f --replace-fail ${ghostty}/bin/ghostty $out/bin/ghostty
        fi
      done
    '';
  };
in
{
  # same home-manager configuration as air-nixos (niri, Noctalia, ghostty font size)
  imports = [ ../air-nixos/home.nix ];

  programs.ghostty.package = ghosttySoftwareGl;
}
