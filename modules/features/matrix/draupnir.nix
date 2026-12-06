{self, ...}: {
  flake.nixosModules.draupnir = {
    config,
    lib,
    pkgs,
    ...
  }: {
    lantian.harden.draupnir = {
      enable = false;
      enableConfinement = false;
      bindPaths = ["/var/lib/draupnir"];
    };
    systemd.services.draupnir.serviceConfig.WorkingDirectory = lib.mkForce "/";
    sops.secrets."mjolnir_access_token" = {
      sopsFile = self.secrets.synapse;
    };
    sops.secrets."draupnir_antispam_secret".sopsFile = self.secrets.synapse;

    services.draupnir = {
      enable = true;
      package = pkgs.draupnir;
      settings = {
        homeserverUrl = "http://localhost:8008";
        rawHomeserverUrl = "https://mistyttm.dev";
        managementRoom = "#admin:mistyttm.dev";
        # Continuwuity's antispam hook calls this; 8080 is taken by the personal site.
        web = {
          enabled = true;
          address = "127.0.0.1";
          port = 8090;
          synapseHTTPAntispam.enabled = true;
        };
      };

      secrets.accessToken = config.sops.secrets."mjolnir_access_token".path;
      secrets.web.synapseHTTPAntispam.authorization = config.sops.secrets."draupnir_antispam_secret".path;
    };
  };
}
