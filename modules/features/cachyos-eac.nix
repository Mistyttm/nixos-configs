{inputs, ...}: {
  flake-file.inputs.chaotic = {
    url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    group = "desktop";
  };

  # Adds an `eac` specialisation (CachyOS-signed kernel + EAC service) next to every generation.
  # Needs Secure Boot set up with sbctl and the CachyOS EAC CA enrolled in db.
  flake.nixosModules.cachyosEac = {
    config,
    lib,
    pkgs,
    ...
  }: let
    esp = config.boot.loader.efi.efiSysMountPoint;
    signed = pkgs.systemd-boot-cachyos-signed;
    sbctlDb = "/var/lib/sbctl/keys/db/db.pem";
  in {
    imports = [inputs.chaotic.nixosModules.cachyos-eac];

    # Only the EAC bits of Nyx; its full overlay drags in a lot more.
    nixpkgs.overlays = [
      (final: prev: let
        nyx = inputs.chaotic.overlays.default final prev;
        # archive.cachyos.org serves HTML with a 200, so try the mirror first: chaotic-cx/nyx#4038
        eacPackages = nyx.linuxPackages_cachyos-eac-bin.override {
          fetchurl = args: prev.fetchurl (args // {urls = lib.reverseList args.urls;});
        };
      in {
        inherit (nyx) zfs_cachyos nvidia_cachyos linuxPackages_cachyos;
        linuxPackages_cachyos-eac-bin = eacPackages;
        systemd-boot-cachyos-signed = eacPackages.signedBootloader;
        systemd_cachyos-eac = eacPackages.systemdWithSignedBootloader;
      })
    ];

    chaotic.cachyos-eac.enable = true;

    boot.loader.grub.enable = false;

    # Nyx rebuilds systemd just to ship the signed EFI; copying it onto the ESP below avoids that.
    systemd.package = lib.mkForce pkgs.systemd;

    boot.loader.systemd-boot = {
      configurationLimit = lib.mkDefault 3; # 511M ESP; each generation is two kernel+initrd pairs
      extraInstallCommands = ''
        for f in ${esp}/EFI/systemd/systemd-bootx64.efi ${esp}/EFI/BOOT/BOOTX64.EFI; do
          ${pkgs.coreutils}/bin/install -Dm644 ${signed}/systemd-bootx64.efi.signed "$f"
        done

        # Sign normal kernels with our own key; never re-sign CachyOS-signed ones.
        if [ -f ${sbctlDb} ]; then
          for f in ${esp}/EFI/nixos/*-bzImage.efi; do
            ${pkgs.sbsigntool}/bin/sbverify --cert ${signed.certificate} "$f" >/dev/null 2>&1 && continue
            ${pkgs.sbsigntool}/bin/sbverify --cert ${sbctlDb} "$f" >/dev/null 2>&1 && continue
            ${pkgs.sbctl}/bin/sbctl sign "$f"
          done
        fi
      '';
    };

    # Nyx's set only has the kernel and signed modules; borrow userspace tools from the default set.
    specialisation.eac.configuration.boot.kernelPackages = lib.mkForce (pkgs.linuxPackages_cachyos-eac-bin.extend (_: _: {
      inherit (pkgs.linuxPackages) cpupower;
    }));

    # EAC's installer escapes Proton's container via flatpak-spawn --host when Steam didn't launch the game (e.g. Heroic).
    specialisation.eac.configuration.services.flatpak.enable = true;

    environment.systemPackages = [pkgs.sbctl pkgs.sbsigntool];
  };
}
