{self, ...}: {
  flake.nixosModules.thedogparkConfiguration = {pkgs, ...}: {
    # import any other modules from here
    imports = with self.nixosModules; [
      thedogparkHardware
      thedogparkHomeManager
      system-essentials
      auto-upgrade-reboot
      misty
      cli-tools
      nix-ld
      fail2ban
      crowdsec
      matrix
      motd
      prometheus-exporter
      deploy-jump
    ];

    networking.hostName = "thedogpark";

    boot = {
      kernelPackages = pkgs.linuxPackages_latest;
    };

    doggate = {
      nginx = {
        enable = true;
      };
      wireguard = {
        enable = true;
      };
      ssh.hardened = true;
      crowdsec = {
        enable = false;
        console.enable = true;
        homepage.enable = true;
        trustedHttpRoutes = {
          "mistyttm.dev" = ["/_matrix/" "/_synapse/client/"];
          "jellyfin.mistyttm.dev" = ["/"];
          "seerr.mistyttm.dev" = ["/"];
          "discord-media.mistyttm.dev" = ["/"];
        };
        notFoundHttpRoutes = {
          "mistyttm.dev" = [
            "/_matrix/client/v1/media/"
            "/_matrix/media/"
            "/_matrix/client/unstable/org.matrix.msc2965/"
            # Routine capability probes/lookups that 404 on a normal Synapse
            "/_matrix/client/v3/room_keys/"
            "/_matrix/client/v3/user/"
            "/_matrix/client/unstable/org.matrix.msc3575/"
            "/_matrix/client/unstable/org.matrix.simplified_msc3575/"
            "/_matrix/client/unstable/org.matrix.msc3814.v1/"
          ];
        };
        trustedIps = ["10.100.0.0/24"];
      };
    };
    nixpkgs.config.cudaSupport = true;

    environment.systemPackages = with pkgs; [
      nodejs
      direnv
      nil
      packwiz
      cron
      nix-ld
      tmux
      nano
    ];

    networking.firewall.allowedTCPPorts = [
      5173
      24464
      8448
      443
      3478
      5349
      9005
      8888
    ];
    networking.firewall.allowedUDPPorts = [
      5173
      24464
      3478
      5349
    ];
    networking.firewall.allowedTCPPortRanges = [
      {
        from = 2456;
        to = 2458;
      }
    ];
    networking.firewall.allowedUDPPortRanges = [
      {
        from = 2456;
        to = 2458;
      }
      {
        from = 49152;
        to = 65535;
      }
    ];

    programs.nh.flake = "/home/misty/nixos-configs";

    # Journal had grown to 4G on the 62G disk.
    services.journald.settings.Journal.SystemMaxUse = "500M";

    system.stateVersion = "25.11";
  };
}
