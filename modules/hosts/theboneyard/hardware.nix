{...}: {
  # Placeholder for the HostHatch storage VPS (KVM, virtio, BIOS boot like
  # thedogpark). Replace with `nixos-generate-config --show-hardware-config`
  # output after install; the label lets it build before the box exists.
  flake.nixosModules.theboneyardHardware = {
    lib,
    modulesPath,
    ...
  }: {
    imports = [
      (modulesPath + "/profiles/qemu-guest.nix")
    ];

    boot.initrd.availableKernelModules = [
      "ahci"
      "xhci_pci"
      "virtio_pci"
      "sr_mod"
      "virtio_blk"
    ];
    boot.kernelModules = ["kvm-amd"];

    fileSystems."/" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "ext4";
    };

    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  };
}
