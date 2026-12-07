# Written by hand, not generated: the VM disk is fixed and found by label.
# Partitions: ESP (FAT32, label ESP) and root (ext4, label nixos). See ~/.claude/plans/niri-vm.md.
{ lib, modulesPath, ... }:
{
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

  boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "usbhid" ];

  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/ESP";
    fsType = "vfat";
    options = [ "fmask=0022" "dmask=0022" ];
  };

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
}
