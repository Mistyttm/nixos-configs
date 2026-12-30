{inputs, ...}: {
  # Not following our nixpkgs keeps the package in cache.manic.systems.
  flake-file.inputs.ncro = {
    url = "github:manic-systems/ncro";
    group = "system";
    excludeFollow = ["nixpkgs"];
  };

  flake.nixosModules.ncro = {lib, ...}: {
    imports = [inputs.ncro.nixosModules.ncro];

    services.ncro = {
      enable = true;
      port = 8501;
      settings = {
        logging.level = "warn";
        upstreams =
          [{url = "https://cache.nixos.org";}]
          ++ map (url: {
            inherit url;
            on_unavailable = "skip";
          }) [
            "https://nix-community.cachix.org"
            "https://opinionatedcache.cachix.org"
            "https://cache.flox.dev"
            "https://cache.nixos-cuda.org"
            "https://nixos-raspberrypi.cachix.org"
          ];
      };
    };

    nix.settings = {
      # cache.nixos.org stays as a direct fallback for when ncro is down.
      substituters = lib.mkForce ["http://localhost:8501" "https://cache.nixos.org"];
      # Matches ncro's route TTL, the winning upstream's compression can change after that.
      narinfo-cache-positive-ttl = 3600;
    };
  };
}
