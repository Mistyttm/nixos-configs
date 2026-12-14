{self, ...}: {
  flake.nixosModules.wireguard = {
    lib,
    config,
    pkgs,
    ...
  }: let
    hostName = config.networking.hostName or "";

    thedogpark = {
      name = "thedogpark";
      publicKey = "azW44KgfL9wjmY/XMlO8vhKUuJVomRB5U6PtGYJYlg8=";
      endpoint = "mistyttm.dev:51820";
      allowedIPs = ["10.100.0.0/24"];
      persistentKeepalive = 25;
      dynamicEndpointRefreshSeconds = 30;
      dynamicEndpointRefreshRestartSeconds = 5;
    };

    profiles = {
      # Template profile for puppypc.
      puppypc = {
        keyName = "puppypc_key";
        allowedUDPPorts = [];
        interfaces.wg0 = {
          ips = ["10.100.0.4/24"];

          peers = [
            thedogpark
          ];
        };
      };

      # Template profile for puppylaptop.
      puppylaptop = {
        keyName = "laptop_key";
        allowedUDPPorts = [];
        interfaces.wg0 = {
          ips = ["10.100.0.3/24"];

          peers = [
            thedogpark
          ];
        };
      };

      # Template profile for thedogpark.
      thedogpark = {
        keyName = "dogpark_key";
        allowedUDPPorts = [51820];
        interfaces.wg0 = {
          ips = ["10.100.0.1/24"];
          listenPort = 51820;

          peers = [
            {
              name = "thekennel";
              publicKey = "PV35fOdFKVsftJ7lh+xVTYxDY9fw4mgN9hwlrDOnzlk=";
              allowedIPs = ["10.100.0.2/32"];
            }
            {
              name = "puppypc";
              publicKey = "3P03yC/x9XLleiWhb3KgiiF9Jei69eMOVOzaqczW5QQ=";
              allowedIPs = ["10.100.0.4/32"];
            }
            {
              name = "puppylaptop";
              publicKey = "YLEqUsdRe8LCXOHK6/8ct3ncSaaCqAoQLjiWWeGVl2s=";
              allowedIPs = ["10.100.0.3/32"];
            }
            {
              name = "puppyphone";
              publicKey = "EGyYm8V/RvQD5FFEXCKpBDAP7Pg5sehfHSdJmqeXIGk=";
              allowedIPs = ["10.100.0.5/32"];
            }
            {
              name = "foodbowl";
              publicKey = "/nUdeg664YeQQ8KDMJ7dz1XNnsmW1OUD6kWW/HShr14=";
              allowedIPs = ["10.100.0.6/32"];
            }
          ];
        };
      };

      # Raspberry Pi 4 (DNS / AdGuard Home).
      foodbowl = {
        keyName = "foodbowl_key";
        allowedUDPPorts = [];
        interfaces.wg0 = {
          ips = ["10.100.0.6/24"];

          peers = [
            thedogpark
          ];
        };
      };

      thekennel = {
        keyName = "thekennel_key";
        allowedUDPPorts = [];
        interfaces.wg0 = {
          ips = ["10.100.0.2/24"];

          peers = [
            thedogpark
          ];
        };
      };
    };

    cfg = config.doggate.wireguard;
    selectedProfileName =
      if cfg.profile == null
      then hostName
      else cfg.profile;
    profile = profiles.${selectedProfileName} or null;
  in {
    options.doggate.wireguard = {
      enable = lib.mkEnableOption "Unified, host-profile-driven WireGuard configuration";

      profile = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "thekennel";
        description = "Profile name to use. Defaults to networking.hostName.";
      };

      extraAllowedUDPPorts = lib.mkOption {
        type = lib.types.listOf lib.types.port;
        default = [];
        description = "Extra UDP ports to open in addition to the selected profile.";
      };

      extraInterfaces = lib.mkOption {
        type = lib.types.attrs;
        default = {};
        description = "Extra or overriding networking.wireguard.interfaces entries.";
      };
    };

    config = lib.mkIf (cfg.enable && profile != null) {
      lantian.harden."wireguard-wg0" = {
        enable = "network";
        enableConfinement = false;
      };
      # Per-host file, so a host can only decrypt its own key. Falls back to the
      # shared file until secrets/wireguard-<profile>.yaml exists.
      sops.secrets.${profile.keyName} = {
        sopsFile = self.secrets."wireguard-${selectedProfileName}" or self.secrets.wireguard;
        owner = "root";
        group = "root";
      };

      environment.systemPackages = with pkgs; [
        wireguard-tools
      ];

      networking.wireguard = {
        enable = true;
        interfaces.wg0 = lib.mkMerge [
          (profile.interfaces.wg0 or {})
          {privateKeyFile = config.sops.secrets.${profile.keyName}.path;}
          cfg.extraInterfaces
        ];
      };

      networking.firewall.allowedUDPPorts = (profile.allowedUDPPorts or []) ++ cfg.extraAllowedUDPPorts;
      networking.firewall.checkReversePath = lib.mkDefault "loose";

      networking.firewall.trustedInterfaces = ["wg0"];
    };
  };
}
