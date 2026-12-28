{self, ...}: {
  flake.nixosModules.nginx = {
    lib,
    config,
    pkgs,
    ...
  }: let
    hostName = config.networking.hostName or "";

    hsts = ''add_header Strict-Transport-Security "max-age=31536000" always;'';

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

            # Passes through the headers thedogpark set instead of overwriting them.
            locations."/" = {
              proxyPass = "http://127.0.0.1:8096";
              proxyWebsockets = true;
              recommendedProxySettings = false;
              extraConfig = ''
                proxy_buffering off;
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $http_x_real_ip;
                proxy_set_header X-Forwarded-For $http_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
                proxy_set_header X-Forwarded-Protocol $http_x_forwarded_proto;
                proxy_set_header X-Forwarded-Host $http_x_forwarded_host;
                proxy_set_header X-Forwarded-Server $hostname;
              '';
            };

            locations."/socket" = {
              proxyPass = "http://127.0.0.1:8096";
              proxyWebsockets = true;
              recommendedProxySettings = false;
              extraConfig = ''
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $http_x_real_ip;
                proxy_set_header X-Forwarded-For $http_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
                proxy_set_header X-Forwarded-Protocol $http_x_forwarded_proto;
                proxy_set_header X-Forwarded-Host $http_x_forwarded_host;
                proxy_set_header X-Forwarded-Server $hostname;
              '';
            };
          };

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
              # Homepage's allowedHosts was set up against nginx's default Host header.
              recommendedProxySettings = false;
              extraConfig = ''
                proxy_set_header Host $proxy_host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header X-Forwarded-Host $host;
                proxy_set_header X-Forwarded-Server $hostname;
              '';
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
              # Homepage's allowedHosts was set up against nginx's default Host header.
              recommendedProxySettings = false;
              extraConfig = ''
                proxy_set_header Host $proxy_host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header X-Forwarded-Host $host;
                proxy_set_header X-Forwarded-Server $hostname;
              '';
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
            # Wildcard covers handles hosted under the PDS domain.
            "pds.mistyttm.dev" = {
              group = "nginx";
              dnsProvider = "porkbun";
              extraDomainNames = ["*.pds.mistyttm.dev"];
            };
            "knot.mistyttm.dev" = {
              group = "nginx";
              dnsProvider = "porkbun";
            };
          };
        };

        # Login endpoints: 6 attempts a minute per client IP, then 429.
        appendHttpConfig = ''
          limit_req_zone $binary_remote_addr zone=login:10m rate=6r/m;
          limit_req_status 429;
        '';

        virtualHosts = {
          # Bare-IP and unknown-Host requests get dropped instead of landing on
          # whichever vhost nginx sorts first.
          "_" = {
            default = true;
            rejectSSL = true;
            extraConfig = "return 444;";
          };

          "mistyttm.dev" = {
            forceSSL = true;
            useACMEHost = "mistyttm.dev";

            listen = [
              {
                addr = "0.0.0.0";
                port = 80;
              }
              {
                addr = "[::]";
                port = 80;
              }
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

            root = "${pkgs.mistyttm-site}";
            extraConfig = hsts;

            # Client-side routes (react-router) all serve index.html.
            locations."/".tryFiles = "$uri /index.html";

            locations."~ ^(/_matrix|/_synapse/(client|admin))" = {
              proxyPass = "http://127.0.0.1:8008";
              # X-Forwarded-For is the client address only, not a client-supplied chain.
              recommendedProxySettings = false;
              extraConfig = ''
                proxy_set_header X-Forwarded-For $remote_addr;
                proxy_set_header X-Forwarded-Proto $scheme;
                proxy_set_header Host $host;
                proxy_set_header X-Real-IP $remote_addr;
                proxy_set_header X-Forwarded-Host $host;
                proxy_set_header X-Forwarded-Server $hostname;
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
                ${hsts}
                add_header Access-Control-Allow-Origin *;
              '';
            };

            locations."/.well-known/matrix/server" = {
              extraConfig = ''
                return 200 '{"m.server": "mistyttm.dev:443"}';
                default_type application/json;
                ${hsts}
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
                proxy_buffering off;
                proxy_set_header Range $http_range;
                proxy_set_header If-Range $http_if_range;
                ${hsts}
                add_header X-Frame-Options "SAMEORIGIN" always;
                add_header X-Content-Type-Options "nosniff" always;
                client_max_body_size 20M;
              '';
            };

            # Case-insensitive: some clients lowercase the path.
            locations."~* ^/Users/AuthenticateByName" = {
              proxyPass = "http://10.100.0.2:8097";
              extraConfig = ''
                limit_req zone=login burst=6 nodelay;
                ${hsts}
              '';
            };

            locations."/socket" = {
              proxyPass = "http://10.100.0.2:8097";
              proxyWebsockets = true;
            };
          };

          "seerr.mistyttm.dev" = {
            useACMEHost = "seerr.mistyttm.dev";
            forceSSL = true;
            extraConfig = hsts;

            locations."/" = {
              proxyPass = "http://10.100.0.2:5055";
              proxyWebsockets = true;
              extraConfig = ''
                proxy_buffering off;
              '';
            };

            locations."~ ^/api/v1/auth/(local|jellyfin|plex)" = {
              proxyPass = "http://10.100.0.2:5055";
              extraConfig = ''
                limit_req zone=login burst=6 nodelay;
              '';
            };
          };

          "wizarr.mistyttm.dev" = {
            useACMEHost = "wizarr.mistyttm.dev";
            forceSSL = true;
            extraConfig = hsts;

            locations."/" = {
              proxyPass = "http://10.100.0.2:5690";
              proxyWebsockets = true;
            };
          };

          "pds.mistyttm.dev" = {
            useACMEHost = "pds.mistyttm.dev";
            forceSSL = true;
            serverAliases = ["*.pds.mistyttm.dev"];
            extraConfig = hsts;

            locations."/" = {
              proxyPass = "http://127.0.0.1:2583";
              proxyWebsockets = true;
              # PDS_BLOB_UPLOAD_LIMIT defaults to 300 MiB.
              extraConfig = ''
                client_max_body_size 300M;
              '';
            };
          };

          # The knot sets its own CORS headers; adding more here breaks them.
          "knot.mistyttm.dev" = {
            useACMEHost = "knot.mistyttm.dev";
            forceSSL = true;
            extraConfig = hsts;

            locations."/" = {
              proxyPass = "http://127.0.0.1:5555";
              proxyWebsockets = true;
              extraConfig = ''
                client_max_body_size 0;
                proxy_request_buffering off;
                proxy_buffering off;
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
        recommendedProxySettings = true;
        recommendedTlsSettings = true;
        appendHttpConfig = profile.appendHttpConfig or "";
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
