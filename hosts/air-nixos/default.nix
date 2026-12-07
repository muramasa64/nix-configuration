{ ... }:
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/desktop-host.nix
  ];

  hardware.asahi.enable = true;

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = false;
}
