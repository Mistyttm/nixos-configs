{self, ...}: {
  flake.nixosModules.bluesky-pds = {
    config,
    lib,
    ...
  }: let
    cfg = config.doggate.pds;
    dataDir = config.services.bluesky-pds.settings.PDS_DATA_DIRECTORY;
    secretNames = [
      "pds_jwt_secret"
      "pds_admin_password"
      "pds_plc_rotation_key"
      "pds_email_smtp_url"
    ];
  in {
    options.doggate.pds.blobDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/pds/blocks";
      description = "Where the PDS stores blobs. The SQLite databases always stay in PDS_DATA_DIRECTORY.";
    };

    config = {
      sops.secrets = lib.genAttrs secretNames (_: {sopsFile = self.secrets.pds;});
      sops.templates."bluesky-pds.env".content = ''
        PDS_JWT_SECRET=${config.sops.placeholder."pds_jwt_secret"}
        PDS_ADMIN_PASSWORD=${config.sops.placeholder."pds_admin_password"}
        PDS_PLC_ROTATION_KEY_K256_PRIVATE_KEY_HEX=${config.sops.placeholder."pds_plc_rotation_key"}
        PDS_EMAIL_SMTP_URL=${config.sops.placeholder."pds_email_smtp_url"}
      '';

      services.bluesky-pds = {
        enable = true;
        pdsadmin.enable = true;
        environmentFiles = [config.sops.templates."bluesky-pds.env".path];
        settings = {
          PDS_HOSTNAME = "pds.mistyttm.dev";
          # 3000 is the upstream default; 2583 is the atproto PDS convention.
          PDS_PORT = 2583;
          PDS_BLOBSTORE_DISK_LOCATION = cfg.blobDir;
          PDS_EMAIL_FROM_ADDRESS = "noreply@mistyttm.dev";
        };
      };

      systemd.tmpfiles.rules = ["d ${cfg.blobDir} 0700 pds pds -"];

      systemd.services.bluesky-pds = {
        unitConfig.RequiresMountsFor = [cfg.blobDir];
        serviceConfig.ReadWritePaths = lib.mkIf (!lib.hasPrefix "${dataDir}/" cfg.blobDir) [cfg.blobDir];
      };

      services.matrix-notify.watchedUnits = ["bluesky-pds.service" "acme-order-renew-pds.mistyttm.dev.service"];
    };
  };
}
