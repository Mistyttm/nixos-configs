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
      publicKey = "vlsKxo+kige3qmRrbBaF2nrIKAzHCHWuGtYOpM6TYHU=";
      endpoint = "mistyttm.dev:51820";
      allowedIPs = ["10.100.0.0/24"];
      persistentKeepalive = 25;
      dynamicEndpointRefreshSeconds = 30;
      dynamicEndpointRefreshRestartSeconds = 5;
    };

    dogparkIp = "10.100.0.1";
    kennelIp = "10.100.0.2";
    foodbowlIp = "10.100.0.6";
    # puppylaptop, puppypc, puppyphone: full access to every peer.
    adminPeers = ["10.100.0.3" "10.100.0.4" "10.100.0.5"];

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

        # Peer-to-peer traffic routed through the hub. Anything else is dropped.
        forward = {
          trusted = adminPeers;
          tcp = [
            {
              from = kennelIp;
              to = foodbowlIp;
              ports = [3000 9100]; # homepage AdGuard widget, node exporter
            }
            {
              from = foodbowlIp;
              to = kennelIp;
              ports = [3100]; # Loki
            }
          ];
        };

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
        inbound = {
          trusted = adminPeers;
          tcp = {
            ${dogparkIp} = [22]; # CI deploy jump (deploy-jump)
            ${kennelIp} = [3000 9100]; # homepage AdGuard widget, Prometheus
          };
        };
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
        inbound = {
          trusted = adminPeers;
          tcp = {
            ${dogparkIp} = [8097 5055 5690]; # nginx upstreams: Jellyfin, Seerr, Wizarr
            ${foodbowlIp} = [3100]; # Loki
          };
        };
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

    # hostname -> wg0 address, from each profile's own interface config.
    peerAddresses = lib.mapAttrs (_: p: lib.head (lib.splitString "/" (lib.head p.interfaces.wg0.ips))) profiles;

    ipt = "iptables -w";

    # Inserted at the top of nixos-fw, ahead of the ports opened on every
    # interface, so wg0 is default-deny. nixos-fw is rebuilt on every reload.
    inboundRules = inbound:
      ["-m conntrack --ctstate ESTABLISHED,RELATED -j nixos-fw-accept"]
      ++ ["-p icmp --icmp-type echo-request -j nixos-fw-accept"]
      ++ map (ip: "-s ${ip} -j nixos-fw-accept") inbound.trusted
      ++ lib.mapAttrsToList (src: ports: "-s ${src} -p tcp -m multiport --dports ${lib.concatMapStringsSep "," toString ports} -j nixos-fw-accept") (inbound.tcp or {})
      ++ ["-j nixos-fw-log-refuse"];

    inboundCommands = inbound:
      lib.concatImapStringsSep "\n" (i: rule: "${ipt} -I nixos-fw ${toString i} -i wg0 ${rule}") (inboundRules inbound);

    # FORWARD isn't managed by the NixOS firewall, so this uses its own chain.
    forwardCommands = forward: let
      chain = "doggate-wg-fwd";
    in ''
      ${ipt} -N ${chain} 2>/dev/null || ${ipt} -F ${chain}
      ${ipt} -C FORWARD -i wg0 -o wg0 -j ${chain} 2>/dev/null || ${ipt} -I FORWARD -i wg0 -o wg0 -j ${chain}
      ${ipt} -A ${chain} -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
      ${lib.concatMapStringsSep "\n" (ip: "${ipt} -A ${chain} -s ${ip} -j ACCEPT") forward.trusted}
      ${lib.concatMapStringsSep "\n" (r: "${ipt} -A ${chain} -s ${r.from} -d ${r.to} -p tcp -m multiport --dports ${lib.concatMapStringsSep "," toString r.ports} -j ACCEPT") (forward.tcp or [])}
      ${ipt} -A ${chain} -j DROP
    '';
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
      assertions = [
        {
          assertion = !config.networking.nftables.enable;
          message = "doggate.wireguard's wg0 firewall rules are iptables-only.";
        }
      ];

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

      # `ssh <host>` reaches every other peer over the tunnel.
      programs.ssh.extraConfig = lib.concatStrings (lib.mapAttrsToList (name: ip: ''
        Host ${name}
          HostName ${ip}
      '') (removeAttrs peerAddresses [selectedProfileName]));

      networking.firewall.allowedUDPPorts = (profile.allowedUDPPorts or []) ++ cfg.extraAllowedUDPPorts;
      networking.firewall.checkReversePath = lib.mkDefault "loose";

      networking.firewall.trustedInterfaces = lib.mkIf (!(profile ? inbound)) ["wg0"];
      networking.firewall.extraCommands = lib.mkMerge [
        (lib.mkIf (profile ? inbound) (inboundCommands profile.inbound))
        (lib.mkIf (profile ? forward) (forwardCommands profile.forward))
      ];

      # Only the hub routes between peers. VPN-Confinement, Docker and
      # puppypc-nat enable forwarding themselves where they need it.
      boot.kernel.sysctl."net.ipv4.ip_forward" = lib.mkIf (profile ? forward) 1;
    };
  };
}
