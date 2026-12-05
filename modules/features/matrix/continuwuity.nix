{self, ...}: let
  continuwuityPort = 6167;
  archiveDir = "/var/lib/exowodus";
in {
  flake.nixosModules.matrix-continuwuity = {config, ...}: {
    sops.secrets."turn_shared_secret".sopsFile = self.secrets.synapse;
    # Re-enable with the smtp block below once mail.mistyttm.dev accepts
    # connections; Continuwuity won't start if its SMTP test fails.
    # sops.secrets."continuwuity_smtp_uri".sopsFile = self.secrets.synapse;

    services.matrix-continuwuity = {
      enable = true;
      settings.global = {
        server_name = "mistyttm.dev";
        address = ["127.0.0.1"];
        port = [continuwuityPort];
        max_request_size = 50 * 1024 * 1024;
        cache_capacity_modifier = 2.0;
        db_cache_capacity_mb = 1024;
        # Token-gated: tokens come from `!admin token issue`.
        allow_registration = false;
        new_user_displayname_suffix = "";
        trusted_servers = ["matrix.org"];
        # Synapse's key, retired when Synapse was stopped for the migration.
        old_verify_keys."ed25519:a_NFDq" = {
          key = "6Sy076KXF6/FLmzBT5wpmYehUS2US5a6d7SKpbcdPwc";
          expired_ts = 1796390674630;
        };
        turn_uris = [
          "turns:mistyttm.dev?transport=udp"
          "turns:mistyttm.dev?transport=tcp"
        ];
        turn_secret_file = "/run/credentials/continuwuity.service/turn_secret";
        allow_prometheus_metrics = true;

        # MSC1929 contact, served at /.well-known/matrix/support.
        well_known = {
          support_email = "matrix@mistyttm.dev";
          support_mxid = "@misty_ttm:mistyttm.dev";
        };

        # Email for account 3PIDs and self-service password resets.
        # smtp = {
        #   connection_uri_file = "/run/credentials/continuwuity.service/smtp_uri";
        #   sender = "Misty TTM Matrix <noreply@mistyttm.dev>";
        # };

        url_preview_domain_contains_allowlist = ["*"];
        require_auth_for_profile_requests = true;
        log = "warn";
      };
    };

    # DynamicUser can't own the sops file.
    systemd.services.continuwuity.serviceConfig.LoadCredential = [
      "turn_secret:${config.sops.secrets."turn_shared_secret".path}"
      # "smtp_uri:${config.sops.secrets."continuwuity_smtp_uri".path}"
    ];

    # Otherwise it falls through to the personal site's catch-all location.
    services.nginx.virtualHosts."mistyttm.dev".locations."= /.well-known/matrix/support".proxyPass = "http://127.0.0.1:${toString continuwuityPort}";

    # Same WireGuard address/port thekennel scraped Synapse on.
    services.nginx.virtualHosts."continuwuity-metrics" = {
      listen = [
        {
          addr = "10.100.0.1";
          port = 9148;
        }
      ];
      locations."= /metrics".proxyPass = "http://127.0.0.1:${toString continuwuityPort}/_continuwuity/metrics";
    };
  };

  # Keeps pre-migration Synapse sessions, passwords and media IDs working.
  # Retire once its "Before removing the proxy" checklist is clear.
  flake.nixosModules.exowodus-proxy = {
    config,
    lib,
    pkgs,
    ...
  }: {
    users.users.exowodus = {
      isSystemUser = true;
      group = "exowodus";
      home = archiveDir;
    };
    users.groups.exowodus = {};

    sops.secrets."registration_shared_secret" = {
      sopsFile = self.secrets.synapse;
      owner = "exowodus";
    };

    environment.systemPackages = [pkgs.exowodus];
    systemd.tmpfiles.rules = ["d ${archiveDir} 0700 exowodus exowodus -"];

    systemd.services.exowodus-proxy = {
      description = "exowodus proxy in front of Continuwuity";
      wantedBy = ["multi-user.target"];
      after = ["continuwuity.service"];
      wants = ["continuwuity.service"];
      serviceConfig = {
        User = "exowodus";
        Group = "exowodus";
        Restart = "on-failure";
        ExecStart = pkgs.writeShellScript "exowodus-proxy" ''
          # Synapse had no macaroon_secret_key, so guest macaroons used this.
          EXOWODUS_SYNAPSE_MACAROON_SECRET="$(cat ${config.sops.secrets."registration_shared_secret".path})"
          export EXOWODUS_SYNAPSE_MACAROON_SECRET
          exec ${lib.getExe pkgs.exowodus} proxy --progress plain \
            --archive ${archiveDir}/archive \
            --listen 127.0.0.1:8008 \
            --upstream http://127.0.0.1:${toString continuwuityPort}
        '';
      };
    };
  };
}
