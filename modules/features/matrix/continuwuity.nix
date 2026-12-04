{...}: let
  # Shared by the exowodus modules below.
  continuwuityPort = 6167;
  relayName = "relay.mistyttm.dev";
  # nginx already owns 8448 on every address.
  relayPort = 8449;
  archiveDir = "/var/lib/exowodus";
  matrixLocation = "~ ^(/_matrix|/_synapse/(client|admin))";
in {
  # Freeze Synapse for exowodus: public Matrix routes return 503 and every
  # other writer is held off. Used during export and import.
  flake.nixosModules.matrix-maintenance = {
    lib,
    pkgs,
    ...
  }: {
    services.nginx.virtualHosts."mistyttm.dev".locations.${matrixLocation} = lib.mkForce {
      extraConfig = ''
        default_type application/json;
        add_header Retry-After 3600 always;
        return 503 '{"errcode":"M_UNKNOWN","error":"Homeserver migration in progress"}';
      '';
    };

    systemd.services.mautrix-discord.enable = false;
    systemd.services.mautrix-discord-sync-direct-chats.enable = false;
    systemd.services.draupnir.enable = false;
    # VACUUM FULL needs free space the size of state_groups_state.
    systemd.timers.synapse-compress-state.enable = false;

    environment.systemPackages = [pkgs.exowodus];
    # Owned by matrix-synapse so exowodus can use Synapse's peer-auth Postgres role.
    systemd.tmpfiles.rules = ["d ${archiveDir} 0700 matrix-synapse matrix-synapse -"];
  };

  # Replaces Synapse on the same server name. Synapse's config (Postgres, users,
  # secrets) stays so the bridge database and rollback remain available.
  flake.nixosModules.matrix-continuwuity = {config, ...}: let
    synapse = config.services.matrix-synapse.settings;
  in {
    systemd.services.matrix-synapse.enable = false;
    # The bridge needs reconfiguring and `exowodus repair-bridge` before it may run.
    systemd.services.mautrix-discord.enable = false;
    systemd.services.mautrix-discord-sync-direct-chats.enable = false;

    services.matrix-continuwuity = {
      enable = true;
      settings.global = {
        server_name = synapse.server_name;
        address = ["127.0.0.1"];
        port = [continuwuityPort];
        max_request_size = 50 * 1024 * 1024;
        # Still token-gated: tokens come from `!admin token issue`.
        allow_registration = true;
        new_user_displayname_suffix = "";
        trusted_servers = ["matrix.org"];
        # Synapse's key; expired when Synapse was stopped for the migration.
        old_verify_keys."ed25519:a_NFDq" = {
          key = "6Sy076KXF6/FLmzBT5wpmYehUS2US5a6d7SKpbcdPwc";
          expired_ts = 1796390674630;
        };
        turn_uris = synapse.turn_uris;
        turn_secret_file = "/run/credentials/continuwuity.service/turn_secret";
      };
    };

    # DynamicUser can't own the sops file.
    systemd.services.continuwuity.serviceConfig.LoadCredential = [
      "turn_secret:${config.sops.secrets."turn_shared_secret".path}"
    ];
  };

  # Import only: the temporary relay exowodus serves original events from, and
  # federation routed straight to Continuwuity while clients still get 503.
  flake.nixosModules.exowodus-relay = {config, ...}: {
    services.matrix-continuwuity.settings.global.trusted_servers = [relayName];

    services.nginx.virtualHosts."mistyttm.dev".locations."~ ^/_matrix/(federation|key)/" = {
      # Ahead of the catch-all Matrix regex.
      priority = 900;
      proxyPass = "http://127.0.0.1:${toString continuwuityPort}";
      extraConfig = ''
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_set_header Host $host;
        client_max_body_size 50M;
      '';
    };

    security.acme.certs.${relayName} = {
      group = "nginx";
      dnsProvider = "porkbun";
      credentialFiles = {
        PORKBUN_API_KEY_FILE = config.sops.secrets."porkbun-api-key".path;
        PORKBUN_SECRET_API_KEY_FILE = config.sops.secrets."porkbun-secret-api-key".path;
      };
    };

    services.nginx.virtualHosts.${relayName} = {
      forceSSL = true;
      useACMEHost = relayName;
      # exowodus doesn't serve delegation itself.
      locations."= /.well-known/matrix/server".extraConfig = ''
        default_type application/json;
        return 200 '{"m.server": "${relayName}:443"}';
      '';
      locations."/" = {
        proxyPass = "https://127.0.0.1:${toString relayPort}";
        extraConfig = ''
          # Relay listener uses a self-signed cert on loopback.
          proxy_ssl_verify off;
          proxy_set_header Host $host;
          proxy_set_header X-Forwarded-For $remote_addr;
          client_max_body_size 50M;
          proxy_read_timeout 300s;
        '';
      };
    };
  };

  # Cutover: keeps old sessions, passwords and media IDs working. Takes Synapse's
  # old port so the existing nginx Matrix location needs no change.
  flake.nixosModules.exowodus-proxy = {
    config,
    lib,
    pkgs,
    ...
  }: {
    systemd.services.exowodus-proxy = {
      description = "exowodus proxy in front of Continuwuity";
      wantedBy = ["multi-user.target"];
      after = ["continuwuity.service"];
      wants = ["continuwuity.service"];
      serviceConfig = {
        User = "matrix-synapse";
        Group = "matrix-synapse";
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
