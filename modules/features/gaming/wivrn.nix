{...}: {
  flake.nixosModules.wivrn = {
    config,
    lib,
    pkgs,
    ...
  }: {
    services.wivrn = {
      enable = true;
      package = pkgs.wivrn.override {
        cudaSupport = true;
      };
      openFirewall = true;
      autoStart = true;
      steam = {
        enable = true;
        inherit (config.programs.steam) package;
        importOXRRuntimes = true;
      };
      config = {
        enable = true;
        json = {
          application = [pkgs.wayvr "--show"];
        };
      };
    };

    # autoStart uses default.target, which is reached before Plasma exports its environment.
    systemd.user.services.wivrn = {
      wantedBy = lib.mkForce ["graphical-session.target"];
      after = ["graphical-session.target"];
      partOf = ["graphical-session.target"];
    };
  };
}
