{ pkgs, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/desktop-host.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  zramSwap.enable = true;

  # UTM: clipboard and screen size through SPICE
  services.qemuGuest.enable = true;
  services.spice-vdagentd.enable = true;

  # to check that the GPU draws: glxinfo -B, vulkaninfo --summary
  environment.systemPackages = with pkgs; [
    mesa-demos
    vulkan-tools
  ];
}
