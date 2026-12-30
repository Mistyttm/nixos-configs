{self, ...}: {
  flake.nixosModules.thedogparkConfiguration = {pkgs, ...}: {
    # import any other modules from here
    imports = with self.nixosModules; [
      thedogparkHardware
      thedogparkHomeManager
      system-essentials
      ncro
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
      bluesky-pds
      # tangled-knot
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
        enable = true;
        console.enable = true;
        homepage.enable = true;
        trustedHttpRoutes = {
          "jellyfin.mistyttm.dev" = ["/"];
          "seerr.mistyttm.dev" = ["/"];
        };
        # API clients get 4xx back all the time: Matrix clients and federating
        # servers, Jellyfin clients asking for artwork that doesn't exist.
        ignoredHttpRoutes = {
          "jellyfin.mistyttm.dev" = [
            "/Items/"
            "/Users/"
            "/UserItems/"
            "/UserImage"
            "/UserFavoriteItems/"
            "/UserViews"
            "/Videos/"
            "/Audio/"
            "/Artists"
            "/Genres"
            "/MusicGenres"
            "/Studios"
            "/Persons"
            "/Shows/"
            "/Movies/"
            "/Trailers"
            "/Playlists"
            "/Collections"
            "/Library/"
            "/LiveTv/"
            "/Sessions"
            "/PlayingItems/"
            "/DisplayPreferences/"
            "/QuickConnect/"
            "/Search/"
            "/System/"
            "/Branding/"
            "/Localization/"
            "/MediaSegments/"
            "/SyncPlay/"
            "/FallbackFont/"
            "/GetUtcTime"
            "/ClientLog/"
            "/socket"
            "/web/"
          ];
          "mistyttm.dev" = [
            "/_matrix/"
            "/_synapse/client/"
            "/_continuwuity/"
            "/.well-known/matrix/"
            "/livekit/"
          ];
          "pds.mistyttm.dev" = ["/xrpc/"];
          "knot.mistyttm.dev" = ["/xrpc/"];
        };
        # Alert-only until `cscli alerts list` shows no false positives.
        simulatedScenarios = [
          "crowdsecurity/http-probing"
          "crowdsecurity/http-crawl-non_statics"
        ];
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

    programs.nh.flake = "/home/misty/nixos-configs";

    # Journal had grown to 4G on the 62G disk.
    services.journald.settings.Journal.SystemMaxUse = "500M";

    system.stateVersion = "25.11";
  };
}
