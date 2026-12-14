{self, ...}: {
  flake.nixosModules.auto-upgrade = {
    config,
    pkgs,
    ...
  }: {
    # tack's patched pins only exist in the store that built them; build + GC-root them first.
    systemd.services.nixos-upgrade = {
      path = [pkgs.jq];
      serviceConfig.StateDirectory = "nixos-upgrade";
      preStart = ''
        src=$(nix flake prefetch --json ${config.system.autoUpgrade.flake} | jq -r .storePath)
        nix-build "$src/.tack" -A _patched -o /var/lib/nixos-upgrade/tack-patched
      '';
    };

    system.autoUpgrade = {
      enable = true;
      flake = "github:Mistyttm/nixos-configs/main";
      upgrade = false;
      flags = [
        "--print-build-logs"
      ];
      dates = "02:00";
      randomizedDelaySec = "45min";
      runGarbageCollection = true;
    };
  };

  flake.nixosModules.auto-upgrade-reboot = {...}: {
    imports = [self.nixosModules.auto-upgrade];

    system.autoUpgrade = {
      allowReboot = true;
      # Checked once the build finishes, so leave room for local builds after `dates`.
      rebootWindow = {
        lower = "01:55";
        upper = "06:00";
      };
    };
  };
}
