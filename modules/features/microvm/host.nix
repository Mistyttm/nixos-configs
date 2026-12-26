{
  inputs,
  self,
  ...
}: {
  flake-file.inputs.microvm = {
    url = "github:microvm-nix/microvm.nix";
    group = "server";
  };

  # Runs services in cloud-hypervisor microVMs, one per guest.
  #
  # Each guest gets a routed tap link: the host is 10.200.0.1 on every tap and
  # guest <name> is 10.200.0.<index>/32. Guests reach the internet through NAT
  # and nothing else: not the host, not each other, not wg0 or any private
  # range. Only the host can open connections to a guest, so nginx, ACME and
  # CrowdSec stay on the host in front of them.
  #
  # Guest state lives in one ext4 image per guest, mounted at /var/lib, at
  # /var/lib/microvms/<name>/var-lib.img on the host. sops reads the guest's own
  # age key from /var/lib/sops-nix/key.txt inside that image, so a guest can
  # only decrypt the secret files encrypted to it.
  flake.nixosModules.microvm-host = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.doggate.microvm;
    hostAddress = "10.200.0.1";
    subnet = "10.200.0.0/24";
    ipt = "iptables -w";
    fwdChain = "doggate-mvm-fwd";
    natChain = "doggate-mvm-nat";
    # Guests may never open connections into these, wg0's 10.100.0.0/24 included.
    privateRanges = [
      "10.0.0.0/8"
      "172.16.0.0/12"
      "192.168.0.0/16"
      "100.64.0.0/10"
      "169.254.0.0/16"
    ];

    guestModule = guest: {...}: {
      imports = [self.nixosModules.sops] ++ guest.modules;

      microvm = {
        hypervisor = "cloud-hypervisor";
        inherit (guest) vcpu mem;
        # Lets the guest report readiness, so microvm@<name> is up only once
        # the guest has booted.
        vsock.cid = 100 + guest.index;
        interfaces = [
          {
            type = "tap";
            id = guest.tap;
            inherit (guest) mac;
          }
        ];
        volumes = [
          {
            image = "var-lib.img";
            mountPoint = "/var/lib";
            size = guest.dataSize;
          }
        ];
        # Boot from an image of this guest's closure instead of sharing the
        # host's whole /nix/store into it.
        storeOnDisk = true;
      };

      # Mounted in initrd so users, sops and services all see the persistent
      # /var/lib from the start.
      fileSystems."/var/lib".neededForBoot = true;

      networking = {
        useNetworkd = true;
        useDHCP = false;
        firewall.allowedTCPPorts = [22] ++ guest.tcpPorts;
      };
      systemd.network.networks."10-uplink" = {
        matchConfig.MACAddress = guest.mac;
        address = ["${guest.address}/32"];
        routes = [
          {
            Gateway = hostAddress;
            GatewayOnLink = true;
          }
        ];
        dns = [
          "1.1.1.1"
          "9.9.9.9"
        ];
      };

      # Only the guest's own key: no SSH host key fallback.
      sops.age.sshKeyPaths = [];
      sops.gnupg.sshKeyPaths = [];

      # Admin shell (pdsadmin and friends) from the host only:
      #   ssh root@10.200.0.<index>
      services.openssh = {
        enable = true;
        listenAddresses = [
          {
            addr = guest.address;
            port = 22;
          }
        ];
        # Kept on the volume so the host key survives reboots of the tmpfs root.
        hostKeys = [
          {
            path = "/var/lib/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
        ];
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "prohibit-password";
        };
      };
      users.users.root.openssh.authorizedKeys.keyFiles = cfg.adminKeyFiles;

      # Nothing in a guest builds or installs packages.
      nix.enable = false;
      documentation.enable = false;

      system.stateVersion = guest.stateVersion;
    };
  in {
    imports = [inputs.microvm.nixosModules.host];

    options.doggate.microvm = {
      adminKeyFiles = lib.mkOption {
        type = lib.types.listOf lib.types.path;
        default = [../users/ssh-keys/${config.networking.hostName}.pub];
        defaultText = lib.literalExpression "[ ../users/ssh-keys/<hostName>.pub ]";
        description = "SSH public keys allowed to log in to every guest as root. Defaults to misty's key on this host.";
      };

      guests = lib.mkOption {
        default = {};
        description = "Services to run in their own microVM.";
        type = lib.types.attrsOf (lib.types.submodule ({
          name,
          config,
          ...
        }: {
          options = {
            index = lib.mkOption {
              type = lib.types.ints.between 2 254;
              description = "Unique per host. The guest is 10.200.0.<index>.";
            };
            modules = lib.mkOption {
              type = lib.types.listOf lib.types.deferredModule;
              default = [];
              description = "NixOS modules that make up the guest.";
            };
            tcpPorts = lib.mkOption {
              type = lib.types.listOf lib.types.port;
              default = [];
              description = "Ports the host may connect to on the guest, besides SSH.";
            };
            vcpu = lib.mkOption {
              type = lib.types.ints.positive;
              default = 1;
            };
            mem = lib.mkOption {
              type = lib.types.ints.positive;
              default = 512;
              description = "RAM in MiB.";
            };
            dataSize = lib.mkOption {
              type = lib.types.ints.positive;
              default = 4096;
              description = "Size of the /var/lib image in MiB. Only used when the image is first created; the raw file is sparse.";
            };
            stateVersion = lib.mkOption {
              type = lib.types.str;
              description = "The guest's system.stateVersion, fixed when it is first deployed.";
            };

            address = lib.mkOption {
              type = lib.types.str;
              readOnly = true;
              default = "10.200.0.${toString config.index}";
            };
            tap = lib.mkOption {
              type = lib.types.str;
              readOnly = true;
              default = "vm-${name}";
            };
            mac = lib.mkOption {
              type = lib.types.str;
              readOnly = true;
              default = "02:00:00:c8:00:${lib.fixedWidthString 2 "0" (lib.toLower (lib.toHexString config.index))}";
            };
          };
        }));
      };
    };

    config = lib.mkIf (cfg.guests != {}) {
      assertions = [
        {
          assertion = !config.networking.nftables.enable;
          message = "doggate.microvm's firewall rules are iptables-only.";
        }
        {
          assertion = let
            indexes = lib.mapAttrsToList (_: g: g.index) cfg.guests;
          in
            lib.length indexes == lib.length (lib.unique indexes);
          message = "doggate.microvm.guests.<name>.index must be unique.";
        }
        {
          assertion = lib.all (name: lib.stringLength "vm-${name}" <= 15) (lib.attrNames cfg.guests);
          message = "doggate.microvm.guests names must be at most 12 characters (interface names are capped at 15).";
        }
      ];

      microvm.vms =
        lib.mapAttrs (_: guest: {
          config = guestModule guest;
        })
        cfg.guests;

      # The taps are recreated each time a guest starts; this puts the host's
      # end of the link back on afterwards.
      systemd.services = lib.mapAttrs' (name: guest:
        lib.nameValuePair "microvm-link-${name}" {
          description = "Host end of the ${name} microVM link";
          after = ["microvm-tap-interfaces@${name}.service"];
          bindsTo = ["microvm-tap-interfaces@${name}.service"];
          before = ["microvm@${name}.service"];
          requiredBy = ["microvm@${name}.service"];
          path = [pkgs.iproute2];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = ''
            ip addr replace ${hostAddress}/32 dev ${guest.tap}
            ip route replace ${guest.address}/32 dev ${guest.tap} src ${hostAddress}
          '';
        })
      cfg.guests;

      networking.networkmanager.unmanaged = ["interface-name:vm-*"];

      boot.kernel.sysctl."net.ipv4.ip_forward" = lib.mkDefault 1;

      networking.firewall.extraCommands = ''
        # Host input from guests: replies only. Inserted ahead of the ports
        # opened on every interface.
        ${ipt} -I nixos-fw 1 -i vm-+ -m conntrack --ctstate ESTABLISHED,RELATED -j nixos-fw-accept
        ${ipt} -I nixos-fw 2 -i vm-+ -j nixos-fw-log-refuse

        # Forwarding: replies, then guest -> internet. Nothing new gets
        # forwarded into a guest (including from other guests and wg0), and
        # guests can't reach private ranges.
        ${ipt} -N ${fwdChain} 2>/dev/null || ${ipt} -F ${fwdChain}
        ${ipt} -C FORWARD -i vm-+ -j ${fwdChain} 2>/dev/null || ${ipt} -I FORWARD -i vm-+ -j ${fwdChain}
        ${ipt} -C FORWARD -o vm-+ -j ${fwdChain} 2>/dev/null || ${ipt} -I FORWARD -o vm-+ -j ${fwdChain}
        ${ipt} -A ${fwdChain} -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
        ${ipt} -A ${fwdChain} -o vm-+ -j DROP
        ${lib.concatMapStringsSep "\n" (range: "${ipt} -A ${fwdChain} -d ${range} -j DROP") privateRanges}
        ${ipt} -A ${fwdChain} -i vm-+ -j ACCEPT
        ${ipt} -A ${fwdChain} -j DROP

        ${ipt} -t nat -N ${natChain} 2>/dev/null || ${ipt} -t nat -F ${natChain}
        ${ipt} -t nat -C POSTROUTING -s ${subnet} -j ${natChain} 2>/dev/null || ${ipt} -t nat -A POSTROUTING -s ${subnet} -j ${natChain}
        ${ipt} -t nat -A ${natChain} ! -o vm-+ -j MASQUERADE
      '';

      networking.firewall.extraStopCommands = ''
        ${ipt} -D FORWARD -i vm-+ -j ${fwdChain} 2>/dev/null || true
        ${ipt} -D FORWARD -o vm-+ -j ${fwdChain} 2>/dev/null || true
        ${ipt} -t nat -D POSTROUTING -s ${subnet} -j ${natChain} 2>/dev/null || true
      '';
    };
  };
}
