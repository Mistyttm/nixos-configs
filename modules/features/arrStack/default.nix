{self, ...}: {
  flake.nixosModules.arrStack = {
    imports = [
      self.nixosModules.bazarr
      self.nixosModules.cleanuparr-service
      self.nixosModules.dispatcharr-service
      self.nixosModules.flaresolverr
      self.nixosModules.prowlarr
      self.nixosModules.radarr
      self.nixosModules.recyclarr
      self.nixosModules.shelfmark
      self.nixosModules.sonarr
      self.nixosModules.tdarr
    ];

    users.groups.media = {
      gid = 986;
    };
  };
}
