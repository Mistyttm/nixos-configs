{self, ...}: {
  flake.nixosModules.matrix = {...}: {
    imports = [
      self.nixosModules.matrix-continuwuity
      self.nixosModules.exowodus-proxy
      self.nixosModules.mautrix-discord
      self.nixosModules.coturn
      self.nixosModules.matrix-livekit
      self.nixosModules.draupnir
      self.nixosModules.matrix-notify
    ];

    services.matrix-notify = {
      enable = true;
      roomId = "!dHiYTmwlzqjHMrmnHq:mistyttm.dev"; # same room, or a separate one for noisier stuff
      watchedUnits = [
        "continuwuity.service"
        "exowodus-proxy.service"
        "postgresql.service"
        "nginx.service"
        "coturn.service"
        "mautrix-discord.service"
        "draupnir.service"
        "livekit.service"
        "lk-jwt-service.service"
        "mistyttmpersonalsite.service"
        "acme-mistyttm.dev.service"
        "acme-jellyfin.mistyttm.dev.service"
      ];
    };
  };
}
