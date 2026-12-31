{...}: {
  flake.nixosModules.gnupg = {
    config,
    pkgs,
    ...
  }: let
    cliHosts = [
      "thekennel"
      "thedogpark"
    ];
    isCliHost = builtins.elem config.networking.hostName cliHosts;
  in {
    programs.gnupg.agent = {
      enable = true;
      enableSSHSupport = true;
      pinentryPackage =
        if isCliHost
        then pkgs.pinentry-curses
        else pkgs.pinentry-qt;
    };
  };

  flake.homeModules.gpg = {
    pkgs,
    lib,
    config,
    ...
  }: let
    cfg = config.gpg;
  in {
    options.gpg = {
      enable = lib.mkEnableOption "GPG with custom public key";

      publicKeySource = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "Path to the public key file (.asc) to import with ultimate trust.";
      };
    };

    config = lib.mkIf cfg.enable {
      programs.gpg = {
        enable = true;
        publicKeys = lib.mkIf (cfg.publicKeySource != null) [
          {
            source = cfg.publicKeySource;
            trust = "ultimate";
          }
        ];
        homedir = "${config.xdg.dataHome}/gnupg";
      };

      services.gpg-agent = {
        enable = true;
        pinentry.package = pkgs.pinentry-qt; # or pinentry-gnome3, pinentry-curses, etc.
      };

      # With lingering, the key import starts the agent before login, so pinentry misses the desktop's theme.
      # Its socket starts it again with the session environment.
      systemd.user.services.gpg-agent-session-env = {
        Unit = {
          Description = "Restart gpg-agent with the graphical session environment";
          After = ["graphical-session-pre.target"];
          PartOf = ["graphical-session.target"];
        };

        Service = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.systemd}/bin/systemctl --user stop gpg-agent.service";
        };

        Install.WantedBy = ["graphical-session.target"];
      };
    };
  };
}
