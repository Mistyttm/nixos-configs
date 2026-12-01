{self, ...}: let
  # HostHatch private VLAN (Sydney). No DHCP on it: addresses are ours to pick.
  # Kept clear of WireGuard (10.100.0.0/24) and the home LAN (192.168.0.0/24).
  privatePrefix = 24;
  storageIp = "10.200.0.2"; # theboneyard
  computeIp = "10.200.0.1"; # thedogpark

  # Everything clients use lives under this one export.
  exportRoot = "/srv";
  clientMountPoint = "/mnt/storagebox";

  # NFS (sec=sys) compares numeric IDs, so service users that own files on
  # the export get the same UID/GID on every host. Picked outside NixOS's
  # dynamic system-user range (400-999) so they can't collide.
  pinnedIds = {
    forgejo = 4000;
  };
in {
  # Second NIC on HostHatch's private network: isolated VLAN, unmetered,
  # jumbo frames. Never put a gateway on it, or all internet traffic gets
  # black-holed. Uses NetworkManager where it's enabled (thedogpark) and
  # systemd-networkd otherwise (theboneyard).
  flake.nixosModules.hosthatch-private = {
    config,
    lib,
    ...
  }: let
    cfg = config.doggate.hosthatchPrivate;
    nm = config.networking.networkmanager.enable;
  in {
    options.doggate.hosthatchPrivate = {
      enable = lib.mkEnableOption "the HostHatch private-network interface";

      address = lib.mkOption {
        type = lib.types.str;
        example = storageIp;
        description = "This host's IPv4 address on the private network (without prefix).";
      };

      macAddress = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "00:22:aa:bb:cc:dd";
        description = ''
          MAC of the private NIC (starts with 00:22; shown in the HostHatch
          panel or `ip link`). Used to pin the interface name, since the
          kernel name changes depending on when the NIC was attached. While
          null, the interface is left unconfigured.
        '';
      };

      interfaceName = lib.mkOption {
        type = lib.types.str;
        default = "priv0";
        readOnly = true;
        description = "Stable name the private NIC is renamed to.";
      };

      mtu = lib.mkOption {
        type = lib.types.ints.positive;
        default = 9000;
        description = "MTU on the private network (HostHatch supports jumbo frames).";
      };
    };

    config = lib.mkIf cfg.enable (lib.mkMerge [
      {
        warnings = lib.optional (cfg.macAddress == null) ''
          doggate.hosthatchPrivate: macAddress is unset on ${config.networking.hostName},
          so the private interface is not configured yet.
        '';
      }

      # Name the NIC by MAC regardless of which network stack manages it.
      (lib.mkIf (cfg.macAddress != null) {
        systemd.network.links."10-${cfg.interfaceName}" = {
          matchConfig.PermanentMACAddress = cfg.macAddress;
          linkConfig = {
            Name = cfg.interfaceName;
            MTUBytes = toString cfg.mtu;
          };
        };
      })

      (lib.mkIf (cfg.macAddress != null && !nm) {
        systemd.network.networks."20-${cfg.interfaceName}" = {
          matchConfig.Name = cfg.interfaceName;
          address = ["${cfg.address}/${toString privatePrefix}"];
          networkConfig = {
            DHCP = "no";
            IPv6AcceptRA = false;
            LinkLocalAddressing = "no";
          };
          # No Gateway= on purpose. Don't hold boot up waiting for it either.
          linkConfig.RequiredForOnline = "no";
        };
      })

      (lib.mkIf (cfg.macAddress != null && nm) {
        networking.networkmanager.ensureProfiles.profiles.hosthatch-private = {
          connection = {
            id = "hosthatch-private";
            type = "ethernet";
            interface-name = cfg.interfaceName;
            autoconnect = true;
          };
          ethernet.mtu = cfg.mtu;
          ipv4 = {
            method = "manual";
            address1 = "${cfg.address}/${toString privatePrefix}";
            never-default = true;
          };
          ipv6.method = "disabled";
        };
      })
    ]);
  };

  # Storage side: a thin box that only serves bytes. NFSv4 over the private
  # network, plus an optional single-node Garage S3 endpoint.
  flake.nixosModules.storagebox-server = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.doggate.storagebox;
    privIf = config.doggate.hosthatchPrivate.interfaceName;
  in {
    imports = [self.nixosModules.hosthatch-private];

    options.doggate.storagebox = {
      enable = lib.mkEnableOption "the NFS storage server for the compute VPS";

      s3 = {
        enable = lib.mkEnableOption "a single-node Garage S3 endpoint on the private network";

        port = lib.mkOption {
          type = lib.types.port;
          default = 3900;
          description = "Port for Garage's S3 API.";
        };
      };
    };

    config = lib.mkIf cfg.enable (lib.mkMerge [
      {
        doggate.hosthatchPrivate = {
          enable = true;
          address = storageIp;
        };

        # NFSv4 only: just 2049/tcp, no portmapper, statd or lockd traffic.
        # rpcbind still runs (the module requires it) but the firewall keeps
        # it off every interface.
        services.nfs = {
          server = {
            enable = true;
            # no_root_squash: tmpfiles on the client runs as root and chowns
            # directories to the service users. Only the compute VPS can mount
            # this, over an isolated VLAN.
            exports = ''
              ${exportRoot}  ${computeIp}(rw,sync,no_subtree_check,no_root_squash)
            '';
          };
          settings.nfsd = {
            vers3 = false;
            "vers4.0" = false;
            "vers4.1" = true;
            "vers4.2" = true;
          };
        };

        networking.firewall.interfaces.${privIf}.allowedTCPPorts = [2049];

        systemd.tmpfiles.rules =
          ["d ${exportRoot} 0755 root root -"]
          ++ lib.mapAttrsToList (
            name: id: "d ${exportRoot}/${name} 0750 ${toString id} ${toString id} -"
          )
          pinnedIds;
      }

      (lib.mkIf cfg.s3.enable {
        # Needs secrets/garage.yaml with `rpc_secret` (`openssl rand -hex 32`).
        sops.secrets."garage_rpc_secret" = {
          sopsFile = self.secrets.garage;
          key = "rpc_secret";
        };
        sops.templates."garage.env".content = ''
          GARAGE_RPC_SECRET=${config.sops.placeholder."garage_rpc_secret"}
        '';

        services.garage = {
          enable = true;
          package = pkgs.garage_2;
          environmentFile = config.sops.templates."garage.env".path;
          settings = {
            # Defaults keep metadata and data under /var/lib/garage, which the
            # module's DynamicUser setup owns. On a storage VPS that's the big disk.
            replication_factor = 1;
            db_engine = "lmdb";
            # Single node: RPC never needs to leave the box.
            rpc_bind_addr = "127.0.0.1:3901";
            rpc_public_addr = "127.0.0.1:3901";
            # Listens on all addresses so startup doesn't race the private NIC;
            # the firewall only lets it in on that interface.
            s3_api = {
              api_bind_addr = "[::]:${toString cfg.s3.port}";
              s3_region = "garage";
            };
          };
        };

        networking.firewall.interfaces.${privIf}.allowedTCPPorts = [cfg.s3.port];
      })
    ]);
  };

  # Compute side: mounts the storage box's export.
  flake.nixosModules.storagebox-client = {
    config,
    lib,
    ...
  }: let
    cfg = config.doggate.storagebox.client;
    mountUnit = "${lib.replaceStrings ["/"] ["-"] (lib.removePrefix "/" clientMountPoint)}.mount";
  in {
    imports = [self.nixosModules.hosthatch-private];

    options.doggate.storagebox.client = {
      enable = lib.mkEnableOption "mounting the storage box's NFS export at ${clientMountPoint}";

      services = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        example = ["forgejo"];
        description = ''
          systemd services that keep data on the mount. They refuse to start
          while it's missing, so they never write into the empty local
          directory under the mountpoint.
        '';
      };
    };

    config = lib.mkIf cfg.enable {
      doggate.hosthatchPrivate = {
        enable = true;
        address = computeIp;
      };

      fileSystems.${clientMountPoint} = {
        device = "${storageIp}:${exportRoot}";
        fsType = "nfs";
        options = [
          "nfsvers=4.2"
          "hard"
          "noatime"
          "_netdev"
          # Don't stall boot if the storage box is down; services listed
          # above just won't start until it's back.
          "nofail"
          "x-systemd.mount-timeout=30s"
        ];
      };

      systemd.services = lib.genAttrs cfg.services (_: {
        unitConfig.RequiresMountsFor = [clientMountPoint];
        after = [mountUnit];
      });

      # Match the IDs the storage box uses for its directories.
      users.users.forgejo = lib.mkIf (config.services.forgejo.enable && config.services.forgejo.user == "forgejo") {
        uid = pinnedIds.forgejo;
      };
      users.groups.forgejo = lib.mkIf (config.services.forgejo.enable && config.services.forgejo.group == "forgejo") {
        gid = pinnedIds.forgejo;
      };
    };
  };
}
