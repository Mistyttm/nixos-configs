{...}: {
  flake.nixosModules.cleanuparr-service = {...}: {
    lantian.harden.cleanuparr = {
      enable = false;
      postgresql = true;
      bindPaths = ["/mnt/media"];
    };

    services.cleanuparr = {
      enable = true;
      openFirewall = true;
      group = "media";
      settings.DATABASE_PROVIDER = "postgres";
    };
  };
}
