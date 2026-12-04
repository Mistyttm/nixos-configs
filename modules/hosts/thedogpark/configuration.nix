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
      matrix-maintenance
      matrix-continuwuity
      exowodus-relay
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

    systemd.services.mistyttmpersonalsite = {
      description = "Build and run Vite for the MistyTTM Personal Site in production mode";
      after = ["network.target"];
      wantedBy = ["multi-user.target"];

      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.bash}/bin/bash -c 'cd /home/misty/Documents/mistyttmpersonalsite && ${pkgs.nodejs}/bin/npx vite --mode production --port 8080'";
        WorkingDirectory = "/home/misty/Documents/mistyttmpersonalsite";
        Restart = "on-failure";
        # AmbientCapabilities = "CAP_NET_BIND_SERVICE";
        User = "misty";
        Group = "users";
        Environment = "PATH=${pkgs.nodejs}/bin:${pkgs.nodejs}/lib/node_modules/.bin:${pkgs.bash}/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin";
      };
    };

    system.stateVersion = "25.11";
  };
}
