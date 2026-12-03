{
  inputs,
  self,
  ...
}: {
  flake-file.inputs.microvm = {
    url = "github:microvm-nix/microvm.nix";
    group = "server";
  };

  flake.nixosModules.microvm-host = {
    config,
    lib,
    ...
  }: let
    cfg = config.doggate.microvm;

    guestAddress = guest: "${cfg.subnet}.${toString guest.index}";

    guestModule = name: guest: {
      imports =
        [
          self.nixosModules.service-hardening
        ]
        ++ guest.modules;

      microvm = {
        hypervisor = "cloud-hypervisor";
        inherit (guest) vcpu mem;
        # CIDs 0-2 are reserved; offset keeps them clear of the index range.
        vsock.cid = 1000 + guest.index;

        interfaces = [
          {
            type = "tap";
            id = "vm-${name}";
            mac = "02:00:00:00:00:${lib.fixedWidthString 2 "0" (lib.toHexString guest.index)}";
          }
        ];

        shares = [
          {
            tag = "ro-store";
            source = "/nix/store";
            mountPoint = "/nix/.ro-store";
            proto = "virtiofs";
          }
        ];

        volumes = [
          {
            image = "var.img";
            label = "var";
            mountPoint = "/var";
            size = guest.varSize;
          }
        ];
      };

      fileSystems."/var".neededForBoot = true;

      systemd.network.networks."20-lan" = {
        matchConfig.Type = "ether";
        networkConfig = {
          Address = "${guestAddress guest}/24";
          Gateway = cfg.hostAddress;
          DNS = cfg.hostAddress;
        };
      };

      networking.firewall.allowedTCPPorts = guest.tcpPorts;

      services.openssh = {
        enable = true;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
        };
        # / is tmpfs, so keep the host key on the persistent volume.
        hostKeys = [
          {
            path = "/var/lib/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
        ];
      };
      users.users.root.openssh.authorizedKeys.keyFiles = cfg.authorizedKeyFiles;

      time.timeZone = config.time.timeZone;
      system.stateVersion = guest.stateVersion;
    };
  in {
    imports = [inputs.microvm.nixosModules.host];

    options.doggate.microvm = {
      enable = lib.mkEnableOption "microVM guests on a private, NATed bridge";

      bridge = lib.mkOption {
        type = lib.types.str;
        default = "br-vm";
      };

      subnet = lib.mkOption {
        type = lib.types.str;
        default = "10.200.0";
        description = "First three octets of the guest /24; the host takes .1.";
      };

      hostAddress = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        default = "${cfg.subnet}.1";
      };

      blockedForwardCidrs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = ["10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "100.64.0.0/10" "169.254.0.0/16"];
        description = "Destinations guests may not reach through the host (LAN, WireGuard, etc).";
      };

      authorizedKeyFiles = lib.mkOption {
        type = lib.types.listOf lib.types.path;
        default = config.users.users.misty.openssh.authorizedKeys.keyFiles or [];
        defaultText = lib.literalExpression "config.users.users.misty.openssh.authorizedKeys.keyFiles";
        description = "SSH keys allowed to log in as root on every guest.";
      };

      guests = lib.mkOption {
        default = {};
        type = lib.types.attrsOf (lib.types.submodule ({config, ...}: {
          options = {
            index = lib.mkOption {
              type = lib.types.ints.between 2 254;
              description = "Last octet of the guest's IP; also used for its MAC.";
            };
            address = lib.mkOption {
              type = lib.types.str;
              readOnly = true;
              default = guestAddress config;
            };
            modules = lib.mkOption {
              type = lib.types.listOf lib.types.deferredModule;
              default = [];
            };
            tcpPorts = lib.mkOption {
              type = lib.types.listOf lib.types.port;
              default = [];
            };
            vcpu = lib.mkOption {
              type = lib.types.ints.positive;
              default = 1;
            };
            mem = lib.mkOption {
              type = lib.types.ints.positive;
              default = 1024;
              description = "RAM in MiB.";
            };
            varSize = lib.mkOption {
              type = lib.types.ints.positive;
              default = 4096;
              description = "Size in MiB of the persistent /var volume.";
            };
            # Pinned per guest: bumping it can trigger state migrations.
            stateVersion = lib.mkOption {
              type = lib.types.str;
            };
          };
        }));
      };
    };

    config = lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = let
            idx = lib.mapAttrsToList (_: g: g.index) cfg.guests;
          in
            lib.length idx == lib.length (lib.unique idx);
          message = "doggate.microvm.guests: every guest needs a unique index.";
        }
      ];

      # Every guest here is cloud-hypervisor with a vsock CID, so readiness is reported.
      microvm.host.useNotifySockets = true;

      microvm.vms =
        lib.mapAttrs (name: guest: {
          config = guestModule name guest;
        })
        cfg.guests;

      # networkd owns only the VM bridge and taps; NetworkManager keeps the rest.
      systemd.network = {
        enable = true;
        wait-online.enable = false;
        netdevs."10-${cfg.bridge}".netdevConfig = {
          Name = cfg.bridge;
          Kind = "bridge";
        };
        networks."10-${cfg.bridge}" = {
          matchConfig.Name = cfg.bridge;
          networkConfig = {
            Address = "${cfg.hostAddress}/24";
            ConfigureWithoutCarrier = true;
          };
          linkConfig.RequiredForOnline = "no";
        };
        networks."11-vm-taps" = {
          matchConfig.Name = "vm-*";
          networkConfig.Bridge = cfg.bridge;
          linkConfig.RequiredForOnline = "no";
        };
      };
      networking.networkmanager.unmanaged = ["interface-name:${cfg.bridge}" "interface-name:vm-*"];

      # Guests resolve through the host's resolved (and so the LAN AdGuard).
      services.resolved.settings.Resolve.DNSStubListenerExtra = cfg.hostAddress;
      networking.firewall.interfaces.${cfg.bridge} = {
        allowedTCPPorts = [53];
        allowedUDPPorts = [53];
      };

      networking.nat = {
        enable = true;
        internalInterfaces = [cfg.bridge];
        # Inserted ahead of the NAT module's ACCEPT so guests only get the internet.
        extraCommands =
          lib.concatMapStrings (cidr: ''
            iptables -w -t filter -I nixos-filter-forward 1 -i ${cfg.bridge} -d ${cidr} -j DROP
          '')
          cfg.blockedForwardCidrs;
      };
    };
  };
}
