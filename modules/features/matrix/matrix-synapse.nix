{self, ...}: {
  flake.nixosModules.matrix-synapse = {
    config,
    pkgs,
    ...
  }: {
    lantian.harden."matrix-synapse" = {
      enable = false;
      enableConfinement = false;
      postgresql = true;
      bindPaths = ["/var/lib/matrix-synapse"];
    };
    sops.secrets."registration_shared_secret" = {
      sopsFile = self.secrets.synapse;
      owner = "matrix-synapse";
      group = "matrix-synapse";
    };
    sops.secrets."turn_shared_secret" = {
      sopsFile = self.secrets.synapse;
      owner = "matrix-synapse";
      group = "matrix-synapse";
    };
    sops.secrets."smtp_pass" = {
      sopsFile = self.secrets.synapse;
      owner = "matrix-synapse";
      group = "matrix-synapse";
    };
    sops.templates."synapse-shared-secret-auth.yaml" = {
      owner = "matrix-synapse";
      group = "matrix-synapse";
      content = ''
        modules:
          - module: "shared_secret_authenticator.SharedSecretAuthProvider"
            config:
              shared_secret: "${config.sops.placeholder."shared_secret_auth_config"}"
      '';
    };

    services.matrix-synapse = {
      enable = true;
      extras = [
        "cache-memory" # Provide statistics about caching memory consumption
        "jwt" # JSON Web Token authentication
        "oidc" # OpenID Connect authentication
        "postgres" # PostgreSQL database backend
        # "saml2" # SAML2 authentication
        "sentry" # Error tracking and performance metrics
        "systemd" # Provide the JournalHandler used in the default log_config
        "url-preview" # Support for oEmbed URL previews
      ];
      extraConfigFiles = [
        config.sops.secrets."smtp_pass".path
        config.sops.templates."synapse-shared-secret-auth.yaml".path
      ];
      plugins = [
        pkgs.matrix-synapse-plugins.matrix-synapse-shared-secret-auth
      ];
      settings = {
        enable_registration = false;
        enable_registration_without_verification = false;
        registration_requires_token = true;
        server_name = "mistyttm.dev";
        public_baseurl = "https://mistyttm.dev";
        email = {
          smtp_host = "mail.mistyttm.dev";
          smtp_port = 587;
          smtp_user = "noreply@mistyttm.dev";
          notif_from = "Misty TTM Matrix <noreply@mistyttm.dev>";
          app_name = "my_branded_matrix_server";
          enable_notifs = true;
          notif_for_new_users = false;
          require_transport_security = true;
          invite_client_location = "https://app.element.io";
          validation_token_lifetime = "15m";
          subjects = {
            message_from_person_in_room = "[%(app)s] You have a message on %(app)s from %(person)s in the %(room)s room...";
            message_from_person = "[%(app)s] You have a message on %(app)s from %(person)s...";
            messages_from_person = "[%(app)s] You have messages on %(app)s from %(person)s...";
            messages_in_room = "[%(app)s] You have messages on %(app)s in the %(room)s room...";
            messages_in_room_and_others = "[%(app)s] You have messages on %(app)s in the %(room)s room and others...";
            messages_from_person_and_others = "[%(app)s] You have messages on %(app)s from %(person)s and others...";
            invite_from_person_to_room = "[%(app)s] %(person)s has invited you to join the %(room)s room on %(app)s...";
            invite_from_person = "[%(app)s] %(person)s has invited you to chat on %(app)s...";
            password_reset = "[%(server_name)s] Password reset";
            email_validation = "[%(server_name)s] Validate your email";
          };
        };
        database = {
          name = "psycopg2";
          args = {
            user = "matrix-synapse";
            database = "matrix-synapse";
            host = "/run/postgresql";
            cp_min = 5;
            cp_max = 10;
          };
          allow_unsafe_locale = true;
        };
        enable_metrics = true;

        listeners = [
          {
            port = 8008;
            bind_addresses = ["127.0.0.1"];
            type = "http";
            tls = false;
            x_forwarded = true;
            resources = [
              {
                names = [
                  "client"
                  "federation"
                ];
                compress = false;
              }
            ];
          }
          {
            port = 9148;
            bind_addresses = ["127.0.0.1" "10.100.0.1"];
            type = "metrics";
            tls = false;
            resources = [];
          }
        ];
        registration_shared_secret_path = config.sops.secrets."registration_shared_secret".path;

        # TURN Server
        turn_uris = [
          "turns:mistyttm.dev?transport=udp"
          "turns:mistyttm.dev?transport=tcp"
        ];
        turn_shared_secret_path = config.sops.secrets."turn_shared_secret".path;
        turn_user_lifetime = 86400000;
        turn_allow_guests = true;

        # URL Previews
        url_preview_enabled = true;
        url_preview_ip_range_blacklist = [
          "127.0.0.0/8"
          "10.0.0.0/8"
          "172.16.0.0/12"
          "192.168.0.0/16"
          "100.64.0.0/10"
          "192.0.0.0/24"
          "169.254.0.0/16"
          "192.88.99.0/24"
          "198.18.0.0/15"
          "192.0.2.0/24"
          "198.51.100.0/24"
          "203.0.113.0/24"
          "224.0.0.0/4"
          "::1/128"
          "fe80::/10"
          "fc00::/7"
        ];
        max_spider_size = "20M";

        # Retention policy baseline:
        # - Shorter default retention for general rooms.
        # - Allow private rooms to keep longer history via room-specific retention state.
        retention = {
          enabled = true;
          default_policy = {
            min_lifetime = "7d";
            max_lifetime = "180d";
          };
          allowed_lifetime_min = "1d";
          allowed_lifetime_max = "1460d";
          purge_jobs = [
            {
              interval = "12h";
              shortest_max_lifetime = "1d";
              longest_max_lifetime = "30d";
            }
            {
              interval = "1d";
              shortest_max_lifetime = "31d";
              longest_max_lifetime = "1460d";
            }
          ];
        };

        # Keep local uploads longer than remote media cache.
        media_retention = {
          remote_media_lifetime = "10d";
          local_media_lifetime = "365d";
        };

        # Rate Limiting
        rc_message = {
          per_second = 100;
          burst_count = 200;
        };
        rc_registration = {
          per_second = 0.1;
          burst_count = 3;
        };
        rc_registration_token_validity = {
          per_second = 0.1;
          burst_count = 3;
        };
        rc_joins = {
          local = {
            per_second = 10;
            burst_count = 20;
          };
          remote = {
            per_second = 10;
            burst_count = 20;
          };
        };
        rc_joins_per_room = {
          per_second = 10;
          burst_count = 20;
        };
        rc_invites = {
          per_room = {
            per_second = 10;
            burst_count = 20;
          };
          per_user = {
            per_second = 10;
            burst_count = 20;
          };
          per_issuer = {
            per_second = 10;
            burst_count = 20;
          };
          rc_third_party_invite = {
            per_second = 10;
            burst_count = 20;
          };
        };
        # Presence Tracking
        # Presence fans out to every member of every shared room (including
        # large federated and bridged rooms) and is one of Synapse's most
        # expensive features. Set to true to get online indicators back.
        presence.enabled = false;

        # Defaults (global_factor 0.5) send almost everything to Postgres.
        # Autotuning (needs jemalloc, which the NixOS module preloads by
        # default) evicts entries once Synapse's memory passes the target.
        caches = {
          global_factor = 4.0;
          event_cache_size = "50K";
          cache_autotuning = {
            max_cache_memory_usage = "4096M";
            target_cache_memory_usage = "3072M";
            min_cache_ttl = "5m";
          };
        };

        # Avatar MIME type
        allowed_avatar_mimetypes = [
          "image/png"
          "image/jpeg"
          "image/gif"
          "image/webp" # mautrix-discord fetches animated Discord avatars as animated webp
        ];
        max_avatar_size = "10M";
      };
    };

    users.users.matrix-synapse.extraGroups = ["mautrix-discord"];

    services.postgresql = {
      enable = true;
      package = pkgs.postgresql_16;
      # Sized for thedogpark (15 GiB RAM, 4 vCPU, SSD). Stock defaults
      # (128 MB shared_buffers) left the ~29 GB Synapse DB with a ~77% buffer
      # cache hit ratio. Changing shared_buffers restarts PostgreSQL.
      settings = {
        shared_buffers = "4GB";
        effective_cache_size = "10GB";
        work_mem = "32MB";
        maintenance_work_mem = "1GB";
        wal_buffers = "16MB";
        min_wal_size = "1GB";
        max_wal_size = "4GB";
        checkpoint_completion_target = 0.9;
        random_page_cost = 1.1;
        effective_io_concurrency = 200;
        max_worker_processes = 4;
        max_parallel_workers = 4;
        max_parallel_workers_per_gather = 2;
        max_parallel_maintenance_workers = 2;
        huge_pages = "try";
      };
      ensureDatabases = [
        "mautrix-discord"
        "matrix-synapse"
      ];
      ensureUsers = [
        {
          name = "mautrix-discord";
          ensureDBOwnership = true;
        }
        {
          name = "matrix-synapse";
          ensureDBOwnership = true;
        }
      ];
    };
  };
}
