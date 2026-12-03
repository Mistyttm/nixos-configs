{...}: {
  flake.nixosModules.bootloader = {
    config,
    lib,
    ...
  }: {
    boot = {
      kernel = {
        sysctl = {
          "net.ipv4.ip_forward" = lib.mkDefault 1;
        };
      };

      extraModprobeConfig = ''
        options binder_linux devices="binder,hwbinder,vndbinder"
      '';

      # Enable "Silent Boot"
      consoleLogLevel = 0;
      kernelParams = [
        "quiet"
        "boot.shell_on_fail"
        "loglevel=3"
        "rd.systemd.show_status=false"
        "rd.udev.log_level=3"
        "udev.log_priority=3"
      ];
      kernelModules = [
        "ntsync"
        "binder_linux"
        "ashmem_linux"
      ];

      loader = {
        efi = {
          canTouchEfiVariables = !(config.boot.loader.grub.enable && config.boot.loader.grub.efiInstallAsRemovable);
        };
        grub =
          if config.networking.hostName == "thedogpark"
          then {
            enable = true;
            device = "/dev/vda";
          }
          else if config.networking.hostName == "foodbowl"
          then {
            enable = false;
          }
          else {
            enable = lib.mkDefault true;
            efiSupport = true;
            efiInstallAsRemovable = true;
            devices = ["nodev"];
          };
        timeout = lib.mkDefault 5;
      };
    };
  };
}
