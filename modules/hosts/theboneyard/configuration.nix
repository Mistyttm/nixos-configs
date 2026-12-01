{self, ...}: {
  # HostHatch Sydney storage VPS (1 GB RAM, 2 vCPU). Serves storage to
  # thedogpark over the private network and nothing else: no builds, no
  # local evaluation, no auto-upgrade (any of those would OOM it).
  flake.nixosModules.theboneyardConfiguration = {
    lib,
    pkgs,
    ...
  }: {
    imports = with self.nixosModules; [
      theboneyardHardware
      theboneyardHomeManager
      system-essentials
      zram
      misty
      cli-tools
      node-exporter
      storagebox-server
    ];

    networking.hostName = "theboneyard";

    boot.kernelPackages = pkgs.linuxPackages_latest;

    doggate = {
      wireguard.enable = true;
      ssh.hardened = true;

      storagebox = {
        enable = true;
        s3.enable = false;
      };

      # From the HostHatch panel once private networking is on.
      hosthatchPrivate.macAddress = null;
    };

    # systemd-networkd instead of NetworkManager: one less daemon in 1 GB.
    # The public NIC is whatever isn't the (renamed) private one.
    networking = {
      networkmanager.enable = lib.mkForce false;
      useNetworkd = true;
      useDHCP = false;
    };
    systemd.network.networks."10-wan" = {
      matchConfig.Name = ["en*" "eth*"];
      networkConfig.DHCP = "yes";
      linkConfig.RequiredForOnline = "routable";
    };
    # Until macAddress is set the private NIC also matches above and never gets
    # a lease; don't let it hold network-online.target hostage.
    systemd.network.wait-online.anyInterface = true;

    # Desktop-oriented bits from system-essentials that cost RAM for nothing here.
    services = {
      avahi.enable = lib.mkForce false;
      ratbagd.enable = lib.mkForce false;
      pcscd.enable = lib.mkForce false;
      gnome.gnome-keyring.enable = lib.mkForce false;
      fwupd.enable = lib.mkForce false;
    };

    # zram first, then a small swapfile as a last resort before the OOM killer.
    swapDevices = [
      {
        device = "/var/lib/swapfile";
        size = 2048;
      }
    ];

    # Deployed from elsewhere with --build-host/--target-host; the daemon only
    # has to copy closures in, so cap it well under the box's RAM.
    systemd.services.nix-daemon.serviceConfig = {
      MemoryHigh = lib.mkForce "512M";
      MemoryMax = lib.mkForce "768M";
    };
    nix.settings.max-jobs = 1;

    system.stateVersion = "26.11";
  };
}
