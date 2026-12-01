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

    # Public key of theboneyard's WireGuard keypair (`wg genkey | tee key | wg pubkey`).
    # While null, thedogpark does not list theboneyard as a peer.
    theboneyardPublicKey = null;

    profiles = {
      # Template profile for puppypc.
      puppypc = {
        allowedUDPPorts = [];
        interfaces.wg0 = {
          ips = ["10.100.0.4/24"];
          privateKeyFile = config.sops.secrets."puppypc_key".path;

          peers = [
            thedogpark
          ];
        };
      };

      # Template profile for puppylaptop.
      puppylaptop = {
        allowedUDPPorts = [];
        interfaces.wg0 = {
          ips = ["10.100.0.3/24"];
          privateKeyFile = config.sops.secrets."laptop_key".path;

          peers = [
            thedogpark
          ];
        };
      };

      # Template profile for thedogpark.
      thedogpark = {
        allowedUDPPorts = [51820];
        interfaces.wg0 = {
          ips = ["10.100.0.1/24"];
          listenPort = 51820;
          privateKeyFile = config.sops.secrets."dogpark_key".path;

          peers =
            [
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
            ]
            ++ lib.optional (theboneyardPublicKey != null) {
              name = "theboneyard";
              publicKey = theboneyardPublicKey;
              allowedIPs = ["10.100.0.7/32"];
            };
        };
      };

      # Raspberry Pi 4 (DNS / AdGuard Home).
      foodbowl = {
        allowedUDPPorts = [];
        interfaces.wg0 = {
          ips = ["10.100.0.6/24"];
          privateKeyFile = config.sops.secrets."foodbowl_key".path;

          peers = [
            thedogpark
          ];
        };
      };

      # HostHatch storage VPS.
      theboneyard = {
        allowedUDPPorts = [];
        interfaces.wg0 = {
          ips = ["10.100.0.7/24"];
          privateKeyFile = config.sops.secrets."theboneyard_key".path;

          peers = [
            thedogpark
          ];
        };
      };

      thekennel = {
        allowedUDPPorts = [];
        interfaces.wg0 = {
          ips = ["10.100.0.2/24"];
          privateKeyFile = config.sops.secrets."thekennel_key".path;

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
      sops.secrets."laptop_key" = {
        sopsFile = self.secrets.wireguard;
        owner = "root";
        group = "root";
      };

      sops.secrets."puppypc_key" = {
        sopsFile = self.secrets.wireguard;
        owner = "root";
        group = "root";
      };

      sops.secrets."thekennel_key" = {
        sopsFile = self.secrets.wireguard;
        owner = "root";
        group = "root";
      };

      sops.secrets."dogpark_key" = {
        sopsFile = self.secrets.wireguard;
        owner = "root";
        group = "root";
      };

      # Only declared on foodbowl so other hosts don't need this key in
      # secrets/wireguard.yaml before they can activate.
      sops.secrets."foodbowl_key" = lib.mkIf (selectedProfileName == "foodbowl") {
        sopsFile = self.secrets.wireguard;
        owner = "root";
        group = "root";
      };

      sops.secrets."theboneyard_key" = lib.mkIf (selectedProfileName == "theboneyard") {
        sopsFile = self.secrets.wireguard;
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
          cfg.extraInterfaces
        ];
      };

      networking.firewall.allowedUDPPorts = (profile.allowedUDPPorts or []) ++ cfg.extraAllowedUDPPorts;
      networking.firewall.checkReversePath = lib.mkDefault "loose";

      networking.firewall.trustedInterfaces = ["wg0"];
    };
  };
}
