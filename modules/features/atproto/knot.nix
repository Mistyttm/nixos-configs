{
  inputs,
  self,
  ...
}: {
  flake-file.inputs.tangled = {
    url = "git+https://tangled.org/tangled.org/core";
    group = "server";
  };

  flake.nixosModules.tangled-knot = {
    config,
    lib,
    ...
  }: let
    cfg = config.doggate.knot;
  in {
    imports = [inputs.tangled.nixosModules.knot-rs];

    options.doggate.knot.storageDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/knot";
      description = "Where repositories and the LFS store live. Keys stay in the knot's stateDir.";
    };

    config = {
      sops.secrets."knot_master_key".sopsFile = self.secrets.knot;
      sops.templates."knot.env".content = ''
        KNOT_MASTER_KEY=${config.sops.placeholder."knot_master_key"}
      '';

      services.tangled.knot-rs = {
        enable = true;
        environmentFile = config.sops.templates."knot.env".path;
        settings = {
          server = {
            hostname = "knot.mistyttm.dev";
            admins = ["did:plc:5vqw6u3uywubtcutjowwj2eu"];
          };
          atproto.plc_directory = "https://plc.directory";
          contact.email = "contact@mistyttm.dev";
          # SHA-256 repos can't push to or fetch from GitHub.
          git.object_format = "sha1";
          repo.scan_path = "${cfg.storageDir}/repos";
          lfs.store_path = "${cfg.storageDir}/lfs";
          xrpc = {
            trusted_proxy_header = "x-forwarded-for";
            trusted_proxies = ["127.0.0.1" "::1"];
          };
        };
      };

      systemd.services.knot-rs.unitConfig.RequiresMountsFor = [cfg.storageDir];

      services.matrix-notify.watchedUnits = ["knot-rs.service" "acme-order-renew-knot.mistyttm.dev.service"];
    };
  };
}
