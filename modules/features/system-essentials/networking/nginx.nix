{self, ...}: {
  flake.nixosModules.nginx = {
    lib,
    config,
    ...
  }: let
    hostName = config.networking.hostName or "";

    # Listen on this host's wg0 address and forward to a doggate.microvm guest,
    # keeping the client headers thedogpark already set.
    microvmPassthrough = guest: port: {
      listen = [
        {
          addr = "10.100.0.2";
          inherit port;
        }
      ];
      locations."/" = {
        proxyPass = "http://${config.doggate.microvm.guests.${guest}.address}:${toString port}";
        proxyWebsockets = true;
        extraConfig = ''
          proxy_buffering off;
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $http_x_real_ip;
          proxy_set_header X-Forwarded-For $http_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
          proxy_set_header X-Forwarded-Host $http_x_forwarded_host;
        '';
      };
    };

    profiles = {
      thekennel = {
        firewallPorts = [
          8082
          8097
          8098
        ];

        virtualHosts = {
          "jellyfin-internal" = {
            listen = [
              {
                addr = "10.100.0.2";
                port = 8097;
              }
            ];

            locations."/" = {
              proxyPass = "http://127.0.0.1:8096";
              proxyWebsockets = true;
              extraConfig = ''
                proxy_buffering off;
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $http_x_real_ip;
                proxy_set_header X-Forwarded-For $http_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
                proxy_set_header X-Forwarded-Protocol $http_x_forwarded_proto;
                proxy_set_header X-Forwarded-Host $http_x_forwarded_host;
              '';
            };

            locations."/socket" = {
              proxyPass = "http://127.0.0.1:8096";
              proxyWebsockets = true;
              extraConfig = ''
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $http_x_real_ip;
                proxy_set_header X-Forwarded-For $http_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
                proxy_set_header X-Forwarded-Protocol $http_x_forwarded_proto;
                proxy_set_header X-Forwarded-Host $http_x_forwarded_host;
              '';
            };
          };

          # thedogpark proxies these over wg0; the services live in microVMs.
          "seerr-wireguard" = microvmPassthrough "seerr" 5055;
          "wizarr-wireguard" = microvmPassthrough "wizarr" 5690;

          "homepage-lan" = {
            listen = [
              {
                addr = "192.168.0.171";
                port = 8082;
              }
            ];

            locations."/" = {
              proxyPass = "http://127.0.0.1:3000";
              proxyWebsockets = true;
            };
          };

          "homepage-wireguard" = {
            listen = [
              {
                addr = "10.100.0.2";
                port = 8082;
              }
            ];

            locations."/" = {
              proxyPass = "http://127.0.0.1:3000";
              proxyWebsockets = true;
            };
          };
        };
      };

      thedogpark = {
        firewallPorts = [
          80
          443
          8448
        ];

        sopsSecrets = {
          "porkbun-api-key" = {
            sopsFile = self.secrets.porkbun;
          };
          "porkbun-secret-api-key" = {
            sopsFile = self.secrets.porkbun;
          };
        };

        acme = {
          acceptTerms = true;
          defaults.email = "contact@mistyttm.dev";
          certs = {
            "mistyttm.dev" = {
              group = "nginx";
              dnsProvider = "porkbun";
            };
            "jellyfin.mistyttm.dev" = {
              group = "nginx";
              dnsProvider = "porkbun";
            };
            "seerr.mistyttm.dev" = {
              group = "nginx";
              dnsProvider = "porkbun";
            };
            "wizarr.mistyttm.dev" = {
              group = "nginx";
              dnsProvider = "porkbun";
            };
          };
        };

        virtualHosts = {
          "discord-media.mistyttm.dev" = {
            useACMEHost = "mistyttm.dev";
            forceSSL = true;

            locations."/" = {
              proxyPass = "http://localhost:${toString config.services.mautrix-discord.settings.appservice.port}";
              extraConfig = ''
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
              '';
            };
          };

          "mistyttm.dev" = {
            forceSSL = true;
            useACMEHost = "mistyttm.dev";

            listen = [
              {
                addr = "0.0.0.0";
                port = 443;
                ssl = true;
              }
              {
                addr = "[::]";
                port = 443;
                ssl = true;
              }
              {
                addr = "0.0.0.0";
                port = 8448;
                ssl = true;
              }
              {
                addr = "[::]";
                port = 8448;
                ssl = true;
              }
            ];

            locations."/".proxyPass = "http://localhost:8080/";

            locations."~ ^(/_matrix|/_synapse/(client|admin))" = {
              proxyPass = "http://localhost:8008";
              extraConfig = ''
                proxy_set_header X-Forwarded-For $remote_addr;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header Host $host;
                client_max_body_size 50M;
                proxy_http_version 1.1;
                proxy_read_timeout 300s;
                proxy_send_timeout 300s;
              '';
            };

            locations."/.well-known/matrix/client" = {
              extraConfig = ''
                return 200 '{"m.homeserver": {"base_url": "https://mistyttm.dev"}}';
                default_type application/json;
                add_header Access-Control-Allow-Origin *;
              '';
            };

            locations."/.well-known/matrix/server" = {
              extraConfig = ''
                return 200 '{"m.server": "mistyttm.dev:443"}';
                default_type application/json;
                add_header Access-Control-Allow-Origin *;
              '';
            };
          };

          "jellyfin.mistyttm.dev" = {
            useACMEHost = "jellyfin.mistyttm.dev";
            forceSSL = true;

            locations."= /" = {
              return = "302 $scheme://$host/web/";
            };

            locations."/" = {
              proxyPass = "http://10.100.0.2:8097";
              proxyWebsockets = true;
              extraConfig = ''
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header X-Forwarded-Host $http_host;
                proxy_buffering off;
                proxy_set_header Range $http_range;
                proxy_set_header If-Range $http_if_range;
                add_header X-Frame-Options "SAMEORIGIN" always;
                add_header X-Content-Type-Options "nosniff" always;
                add_header X-XSS-Protection "1; mode=block" always;
                add_header Permissions-Policy "...";
                add_header Content-Security-Policy "...";
                client_max_body_size 20M;
              '';
            };

            locations."/socket" = {
              proxyPass = "http://10.100.0.2:8097";
              proxyWebsockets = true;
              extraConfig = ''
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header X-Forwarded-Host $http_host;
              '';
            };
          };
          "seerr.mistyttm.dev" = {
            useACMEHost = "seerr.mistyttm.dev";
            forceSSL = true;

            locations."/" = {
              proxyPass = "http://10.100.0.2:5055";
              proxyWebsockets = true;
              extraConfig = ''
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header X-Forwarded-Host $http_host;
                proxy_buffering off;
              '';
            };
          };
          "wizarr.mistyttm.dev" = {
            useACMEHost = "wizarr.mistyttm.dev";
            forceSSL = true;

            locations."/" = {
              proxyPass = "http://10.100.0.2:5690";
              proxyWebsockets = true;
              extraConfig = ''
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header X-Forwarded-Host $http_host;
              '';
            };
          };
        };
      };
    };

    profile = profiles.${hostName} or null;

    cfg = config.doggate.nginx;
  in {
    options.doggate.nginx.enable = lib.mkEnableOption "Unified, host-profile-driven nginx configuration";

    config = lib.mkIf (cfg.enable && profile != null) {
      lantian.harden.nginx = {
        enable = "network";
        enableConfinement = false;
      };
      systemd.services.nginx.after = ["wireguard-wg0.service" "network-online.target"];
      systemd.services.nginx.wants = ["wireguard-wg0.service" "network-online.target"];

      services.nginx = {
        enable = true;
        # recommendedProxySettings = true;
        recommendedTlsSettings = true;
        virtualHosts = profile.virtualHosts;
        statusPage = true;
      };

      networking.firewall.allowedTCPPorts = profile.firewallPorts or [];

      sops.secrets = lib.mapAttrs (
        _: value:
          value
          // {
            owner = config.users.users.nginx.name;
            group = config.users.users.nginx.group;
          }
      ) (profile.sopsSecrets or {});

      security.acme =
        if profile != null && profile ? acme
        then
          profile.acme
          // {
            certs =
              lib.mapAttrs (
                _: cert:
                  cert
                  // {
                    credentialFiles = {
                      PORKBUN_API_KEY_FILE = config.sops.secrets."porkbun-api-key".path;
                      PORKBUN_SECRET_API_KEY_FILE = config.sops.secrets."porkbun-secret-api-key".path;
                    };
                  }
              )
              profile.acme.certs;
          }
        else {};
    };
  };
}
