{...}: {
  flake.nixosModules.wivrn = {
    config,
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
  };
}
