{...}: {
  flake.nixosModules.tweets-2-bsky = {
    lib,
    config,
    pkgs,
    ...
  }: let
    cfg = config.services.tweets-2-bsky;
    dataDir = "/var/lib/tweets-2-bsky";
  in {
    options.services.tweets-2-bsky = {
      enable = lib.mkEnableOption "tweets-2-bsky, a Twitter/X to Bluesky crossposter";

      package = lib.mkPackageOption pkgs "tweets-2-bsky" {};

      settings = lib.mkOption {
        type = lib.types.submodule {
          freeformType = lib.types.attrsOf (lib.types.oneOf [lib.types.int lib.types.str]);

          options = {
            HOST = lib.mkOption {
              type = lib.types.str;
              default = "127.0.0.1";
              description = ''
                Address the dashboard listens on. Until an account exists, the
                first visitor can register as admin.
              '';
            };

            PORT = lib.mkOption {
              type = lib.types.port;
              default = 3000;
              description = "Port the dashboard listens on.";
            };
          };
        };
        default = {};
        example = {
          POST_WORKER_CONCURRENCY = 2;
          EVENT_LOG_LEVEL = "info";
        };
        description = ''
          Environment variables passed to tweets-2-bsky, see [the upstream
          README](https://github.com/j4ckxyz/tweets-2-bsky#readme). These end
          up in the Nix store: accounts and credentials are entered in the
          dashboard instead.
        '';
      };
    };

    config = lib.mkIf cfg.enable {
      users.users.tweets-2-bsky = {
        isSystemUser = true;
        group = "tweets-2-bsky";
      };
      users.groups.tweets-2-bsky = {};

      systemd.services.tweets-2-bsky = {
        description = "Twitter/X to Bluesky crossposter";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target"];
        wants = ["network-online.target"];

        environment =
          lib.mapAttrs (_: toString) cfg.settings
          // {
            HOME = dataDir;
            TWEETS2BSKY_DATA_DIR = dataDir;
          };

        serviceConfig = {
          ExecStart = lib.getExe cfg.package;
          User = "tweets-2-bsky";
          Group = "tweets-2-bsky";
          StateDirectory = "tweets-2-bsky";
          StateDirectoryMode = "0700";
          UMask = "0077";
          WorkingDirectory = dataDir;
          Restart = "always";
          RestartSec = "5s";
          # Exits with 128+SIGTERM on a normal stop.
          SuccessExitStatus = 143;
        };
      };
    };

    meta.maintainers = with lib.maintainers; [mistyttm];
  };
}
