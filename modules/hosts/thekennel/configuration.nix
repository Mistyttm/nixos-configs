{self, ...}: {
  flake.nixosModules.thekennelConfiguration = {
    config,
    pkgs,
    ...
  }: {
    # import any other modules from here
    imports = with self.nixosModules; [
      thekennelHardware
      thekennelHomeManager
      system-essentials
      auto-upgrade-reboot
      misty
      docker
      fonts
      cli-tools
      nix-ld
      nvidia
      jellyfin
      homepage
      fail2ban
      arrStack
      downloaders
      prometheus-server
      loki-server
      matrix-alertmanager-bot
      vpn-confinement
      microvm-host
    ];

    networking.hostName = "thekennel";

    boot = {
      kernelPackages = pkgs.linuxPackages_latest;
    };

    hardware.nvidia-custom = {
      enable = true;
      driverChannel = "bleeding_edge";
      blacklistNova = true;
      nvidiaContainerToolkit = true;
    };

    doggate = {
      nginx = {
        enable = true;
      };
      wireguard = {
        enable = true;
      };
      # Public-facing (via thedogpark's nginx), so isolated from the LAN.
      microvm = {
        enable = true;
        guests = {
          seerr = {
            index = 11;
            modules = [self.nixosModules.seerr];
            tcpPorts = [5055];
            mem = 1536;
            stateVersion = "26.11";
          };
          wizarr = {
            index = 12;
            modules = [self.nixosModules.wizarr-service];
            tcpPorts = [5690];
            stateVersion = "26.11";
          };
        };
      };
    };

    monitoring.scrapeTargets = [
      {
        job_name = "thedogpark";
        static_configs = [
          {
            targets = [
              "10.100.0.1:9100" # node
              "10.100.0.1:9113" # nginx
              "10.100.0.1:9586" # wireguard
              "10.100.0.1:9148" # synapse
            ];
            labels = {host = "thedogpark";};
          }
        ];
      }
      {
        # Raspberry Pi 4 over WireGuard; reports down until it joins wg0.
        job_name = "foodbowl";
        static_configs = [
          {
            targets = ["10.100.0.6:9100"]; # node
            labels = {host = "foodbowl";};
          }
        ];
      }
    ];

    nixpkgs.config.cudaSupport = true;

    environment.systemPackages = with pkgs; [
      direnv
      nil
      intel-vaapi-driver
      btop # Resource monitor
      ncdu # Disk usage analyzer
      mediainfo # Media file inspector
      mkvtoolnix # MKV manipulation tools
      bc
    ];

    programs.nh.flake = "/home/misty/.nixos";

    environment.sessionVariables = {
      MOZ_DISABLE_RDD_SANDBOX = "1";
      LIBVA_DRIVER_NAME = "nvidia";
    };

    sops.secrets."qnap-media/username" = {
      sopsFile = self.secrets.qnap;
    };

    sops.secrets."qnap-media/password" = {
      sopsFile = self.secrets.qnap;
    };

    sops.templates.qnap-media-cifs = {
      owner = "root";
      group = "root";
      mode = "0400";
      content = ''
        username=${config.sops.placeholder."qnap-media/username"}
        password=${config.sops.placeholder."qnap-media/password"}
      '';
    };

    fileSystems."/mnt/media" = {
      device = "//192.168.0.170/Public/Media";
      fsType = "cifs";
      options = [
        "credentials=/run/secrets/rendered/qnap-media-cifs"
        "rw"
        "vers=3.1.1"
        "_netdev"
        "iocharset=utf8"
        "serverino"
        "gid=986"
        "file_mode=0664"
        "dir_mode=0775"
        "x-systemd.automount"
        "x-systemd.after=network-online.target"
        "x-systemd.requires=network-online.target"
        "x-systemd.mount-timeout=30s"
        "nofail"
      ];
    };

    fileSystems."/mnt/homework" = {
      device = "/dev/disk/by-label/homework";
      fsType = "ext4";
      options = ["nofail" "noatime"];
    };

    systemd.tmpfiles.rules = [
      "d /mnt/homework 2775 misty media -"
      "d /mnt/localExpansion 2775 misty media -"
    ];

    programs.mtr.enable = true;

    system.stateVersion = "24.05";
  };
}
