{self, ...}: {
  flake.nixosModules.puppypcConfiguration = {
    lib,
    pkgs,
    ...
  }: {
    # import any other modules from here
    imports = with self.nixosModules; [
      puppypcHardware
      puppypcHomeManager
      system-essentials
      misty
      audio
      plymouth
      zram
      bluetooth
      docker
      firefox
      lact
      sddm
      plasma
      printing
      prismlauncher
      steam
      wivrn
      fonts
      cli-tools
      nix-ld
      nvidia
      amd-cpu
      obs
      gaming
      appimage
      ollama
      jovian
      cachyosKernel
      cachyosEac
      protonDrive
      openconnect
      skwd
      gpu-screenrecorder
    ];

    networking.hostName = "puppypc";
    # Desktop on Wi-Fi: power save adds latency spikes for no benefit.
    networking.networkmanager.wifi.powersave = false;

    boot = {
      kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-bore-lto-zen4;
      supportedFilesystems = ["ntfs"];
      kernelModules = ["ntsync"];
      binfmt.emulatedSystems = ["aarch64-linux"];
    };

    hardware.nvidia-custom = {
      enable = true;
      modesetting = true;
      driverChannel = "bleeding_edge";
      blacklistNova = true;
      nvidiaContainerToolkit = true;
    };

    # CachyOS only ships signed open modules for the stable branch.
    specialisation.eac.configuration.hardware.nvidia-custom.driverChannel = lib.mkForce "stable";

    doggate.wireguard = {
      enable = true;
    };

    doggate.protonDrive.totp = true;

    nixpkgs.config.cudaSupport = true;

    environment.systemPackages = with pkgs; [
      piper
      gamescope
      texliveFull
      proton-vpn
    ];

    programs.nh.flake = "/home/misty/Documents/nixos-configs-main";

    environment.sessionVariables = {
      MOZ_DISABLE_RDD_SANDBOX = "1";
      LIBVA_DRIVER_NAME = "nvidia";
    };

    networking.firewall.allowedTCPPorts = [
      5173
    ];
    networking.firewall.allowedUDPPorts = [
      5173
    ];

    networking.networkmanager.ensureProfiles.profiles."Wi-Fi 1C5B58 5G" = {
      connection = {
        id = "Wi-Fi 1C5B58 5G";
        type = "wifi";
      };
      ipv4 = {
        dns = "1.1.1.1;8.8.8.8;";
        ignore-auto-dns = true;
      };
      ipv6 = {
        dns = "2606:4700:4700::1111;2606:4700:4700::1001;";
        ignore-auto-dns = true;
      };
    };

    system.stateVersion = "24.05";

    services.sunshineStreaming = {
      enable = true;
      user = "misty";
      hostName = "puppypc";
      openFirewall = true;
      autoStart = true;
      # Stream the center monitor where Steam Big Picture launches.
      outputName = "DP-2";
      # Add extra apps here if needed:
      # extraApps = [
      #   {
      #     name = "Lutris";
      #     detached = [ "${pkgs.lutris}/bin/lutris" ];
      #     image-path = "lutris.png";
      #   }
      # ];
    };

    nixconfig.insecurePackages = [
      "electron-40.10.5"
    ];
  };
}
