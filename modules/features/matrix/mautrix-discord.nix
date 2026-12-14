{self, ...}: {
  flake.nixosModules.mautrix-discord = {
    config,
    lib,
    pkgs,
    ...
  }: let
    # exowodus proxy on Synapse's old port; the README routes encrypted bridges through it.
    homeserverPort = 8008;
    bridgeSettings = config.services.mautrix-discord.settings;

    # mautrix-discord only adds a DM to the user's m.direct when it first
    # creates the portal room (and never for group DMs). Anything created while
    # double puppeting was unavailable stays a "normal" room forever. This
    # periodically merges every bridged DM / group DM portal into m.direct for
    # each double-puppeted user. It only ever adds entries.
    syncDirectChats = pkgs.writeShellApplication {
      name = "mautrix-discord-sync-direct-chats";
      runtimeInputs = [pkgs.coreutils pkgs.curl pkgs.jq config.services.postgresql.package];
      runtimeEnv = {
        HS = bridgeSettings.homeserver.address;
        DOMAIN = bridgeSettings.homeserver.domain;
        PUPPET_PREFIX = "@" + lib.removeSuffix "{{.}}" (bridgeSettings.bridge.username_template or "discord_{{.}}");
        BOT_MXID = "@${bridgeSettings.appservice.bot.username}:${bridgeSettings.homeserver.domain}";
      };
      text = ''
        q() { psql -X -q -At -F $'\t' -d mautrix-discord -c "$1"; }
        uri() { jq -rn --arg s "$1" '$s|@uri'; }
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT

        q "SELECT custom_mxid, access_token, id FROM puppet
           WHERE custom_mxid IS NOT NULL AND access_token IS NOT NULL" |
        while IFS=$'\t' read -r mxid token dcid; do
          [[ "$dcid" =~ ^[0-9]+$ ]] || continue
          # Keep the token off the command line; mktemp files are 0600 and
          # live in the unit's PrivateTmp.
          printf 'Authorization: Bearer %s\n' "$token" > "$tmp/auth"
          auth=(--header "@$tmp/auth")
          pairs="$tmp/pairs"
          : > "$pairs"

          # 1:1 DMs: the other side is recorded on the portal.
          q "SELECT '$PUPPET_PREFIX' || other_user_id || ':$DOMAIN', mxid FROM portal
             WHERE type = 1 AND receiver = '$dcid' AND mxid IS NOT NULL
               AND other_user_id IS NOT NULL" >> "$pairs"

          # Group DMs: file each one under the first other Discord member.
          while read -r room; do
            members=$(curl -sf "''${auth[@]}" "$HS/_matrix/client/v3/rooms/$(uri "$room")/joined_members") || continue
            target=$(jq -r --arg me "$mxid" --arg prefix "$PUPPET_PREFIX" \
              --arg bot "$BOT_MXID" --arg self "$PUPPET_PREFIX$dcid:$DOMAIN" '
                .joined | keys as $k
                | select($k | index($me))
                | [$k[] | select(startswith($prefix) and . != $bot and . != $self)] | first // empty
              ' <<< "$members")
            if [ -n "$target" ]; then
              printf '%s\t%s\n' "$target" "$room" >> "$pairs"
            fi
          done < <(q "SELECT mxid FROM portal WHERE type = 3 AND mxid IS NOT NULL")

          url="$HS/_matrix/client/v3/user/$(uri "$mxid")/account_data/m.direct"
          # Only a 404 means "no m.direct yet". Any other failure must skip
          # this user, or the PUT below would wipe their non-Discord DMs.
          status=$(curl -s -o "$tmp/current" -w '%{http_code}' "''${auth[@]}" "$url") || status=000
          case "$status" in
            200) current=$(cat "$tmp/current") ;;
            404) current='{}' ;;
            *)
              echo "$mxid: GET m.direct failed (HTTP $status), skipping" >&2
              continue
              ;;
          esac
          merged=$(jq -R -s --argjson cur "$current" '
            reduce (split("\n")[] | select(length > 0) | split("\t")) as [$k, $r] ($cur;
              .[$k] = ((.[$k] // []) + [$r] | unique))
          ' "$pairs")

          before=$(jq '[.[]] | flatten | length' <<< "$current")
          after=$(jq '[.[]] | flatten | length' <<< "$merged")
          if [ "$after" -gt "$before" ]; then
            curl -sf -X PUT "''${auth[@]}" -H 'Content-Type: application/json' \
              --data-binary @- "$url" <<< "$merged" > /dev/null
            echo "$mxid: added $((after - before)) room(s) to m.direct"
          fi
        done
      '';
    };
  in {
    lantian.harden.mautrix-discord = {
      enable = true;
      postgresql = true;
      bindPaths = ["/var/lib/mautrix-discord"];
    };
    # Formerly the Synapse shared-secret-auth key; now the as_token of the
    # `doublepuppet` appservice registered on Continuwuity.
    sops.secrets."shared_secret_auth_config".sopsFile = self.secrets.synapse;
    sops.templates."mautrix-discord-env" = {
      content = ''
        MAUTRIX_DISCORD_BRIDGE_LOGIN_SHARED_SECRET=as_token:${config.sops.placeholder."shared_secret_auth_config"}
      '';
    };

    # Only the bridge uses Postgres now. Kept on 16 to match the data directory.
    services.postgresql = {
      enable = true;
      package = pkgs.postgresql_16;
      ensureDatabases = ["mautrix-discord"];
      ensureUsers = [
        {
          name = "mautrix-discord";
          ensureDBOwnership = true;
        }
      ];
    };

    services.mautrix-discord = {
      enable = true;
      environmentFile = config.sops.templates."mautrix-discord-env".path;
      settings = {
        homeserver = {
          address = "http://localhost:${toString homeserverPort}";
          domain = "mistyttm.dev";
        };
        appservice = {
          address = "http://localhost:8009";
          port = 8009;
          hostname = "127.0.0.1";
          database = {
            type = "postgres";
            uri = "postgres:///mautrix-discord?host=/run/postgresql&sslmode=disable";
          };
        };
        bridge = {
          sync_direct_chat_list = true;
          startup_private_channel_create_limit = 20;
          restricted_rooms = true;
          mute_channels_on_create = true;
          federate_rooms = false;
          delete_portal_on_channel_delete = true;
          login_shared_secret_map = {
            "mistyttm.dev" = "$MAUTRIX_DISCORD_BRIDGE_LOGIN_SHARED_SECRET"; # from environmentFile, see below
          };
          direct_media = {
            enabled = false;
            server_name = "discord-media.mistyttm.dev";
          };
          permissions = {
            "mistyttm.dev" = "user";
            "@misty_ttm:mistyttm.dev" = "admin";
          };
          backfill = {
            forward_limits = {
              initial = {
                dm = 50;
                channel = 30;
                thread = 20;
              };
              missed = {
                dm = -1;
                channel = 50;
                thread = 20;
              };
            };
            max_guild_members = 100;
          };
          encryption = {
            allow = true;
            default = true;
            allow_key_sharing = true;
          };
        };
        logging = {
          min_level = "info";
        };
      };
    };

    systemd.services = {
      # discordgo logs every gateway event type it doesn't know about, plus a
      # line per websocket close, which rotates everything useful out of the
      # journal on thedogpark within days.
      mautrix-discord.serviceConfig.LogFilterPatterns = [
        "~unknown event: "
        "~error closing websocket"
      ];

      mautrix-discord-sync-direct-chats = {
        description = "Add bridged Discord DMs to m.direct";
        after = ["mautrix-discord.service" "exowodus-proxy.service" "postgresql.service"];
        requires = ["postgresql.service"];
        serviceConfig = {
          Type = "oneshot";
          User = "mautrix-discord";
          Group = "mautrix-discord";
          ExecStart = lib.getExe syncDirectChats;
          PrivateTmp = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          NoNewPrivileges = true;
          RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6"];
        };
      };
    };

    systemd.timers.mautrix-discord-sync-direct-chats = {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnBootSec = "5min";
        OnUnitActiveSec = "10min";
      };
    };

    nixconfig.insecurePackages = [
      "olm-3.2.16"
    ];
  };
}
