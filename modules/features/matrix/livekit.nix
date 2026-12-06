{self, ...}: let
  livekitPort = 7880;
  livekitTcpPort = 7881;
  jwtPort = 8081;
  # Below coturn's relay range (49152-65535) so the two never fight over a port.
  rtcPorts = {
    from = 47000;
    to = 47999;
  };
in {
  flake.nixosModules.matrix-livekit = {config, ...}: {
    sops.secrets."livekit_keys".sopsFile = self.secrets.synapse;

    services.livekit = {
      enable = true;
      keyFile = config.sops.secrets."livekit_keys".path;
      settings = {
        port = livekitPort;
        rtc = {
          tcp_port = livekitTcpPort;
          port_range_start = rtcPorts.from;
          port_range_end = rtcPorts.to;
          use_external_ip = true;
        };
        # Lets lk-jwt-service see participants leave; api_key must be a key name in livekit_keys.
        webhook = {
          api_key = "lk-jwt-service";
          urls = ["http://127.0.0.1:${toString jwtPort}/sfu_webhook"];
        };
      };
    };

    services.lk-jwt-service = {
      enable = true;
      port = jwtPort;
      livekitUrl = "wss://mistyttm.dev/livekit/sfu";
      keyFile = config.sops.secrets."livekit_keys".path;
    };
    systemd.services.lk-jwt-service.environment.LIVEKIT_FULL_ACCESS_HOMESERVERS = "mistyttm.dev";

    services.matrix-continuwuity.settings.global.matrix_rtc.foci = [
      {
        type = "livekit";
        livekit_service_url = "https://mistyttm.dev/livekit/jwt";
      }
    ];

    services.nginx.virtualHosts."mistyttm.dev".locations = {
      "^~ /livekit/jwt/".proxyPass = "http://127.0.0.1:${toString jwtPort}/";
      "^~ /livekit/sfu/" = {
        proxyPass = "http://127.0.0.1:${toString livekitPort}/";
        proxyWebsockets = true;
        extraConfig = ''
          proxy_buffering off;
          proxy_read_timeout 120s;
          proxy_send_timeout 120s;
        '';
      };
    };

    networking.firewall = {
      allowedTCPPorts = [livekitTcpPort];
      allowedUDPPortRanges = [rtcPorts];
    };
  };
}
