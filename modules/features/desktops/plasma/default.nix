{self, ...}: {
  flake.nixosModules.plasma = {pkgs, ...}: {
    imports = [
      self.nixosModules.kdeconnect
    ];
    services.desktopManager.plasma6.enable = true;

    # printing
    services.printing.enable = true;

    programs.zoom-us.enable = true;

    programs.kde-pim.enable = false;

    environment.plasma6.excludePackages = with pkgs.kdePackages; [
      konsole
      # Update checks are meaningless on NixOS; also drops DiscoverNotifier
      discover
    ];

    # Native Wayland for Electron apps instead of XWayland
    environment.sessionVariables.NIXOS_OZONE_WL = "1";

    environment.systemPackages = with pkgs.kdePackages;
      [
        plasma-browser-integration
        kio
        kio-fuse
        kio-extras
        kio-gdrive
        kaccounts-integration
        kaccounts-providers
        signond
        accounts-qt
        signon-kwallet-extension
        kalk
        skanpage
        filelight
        # wallpaper-engine-plugin
      ]
      ++ (with pkgs; [
        plasma-panel-colorizer
        libaccounts-glib
        bitwarden-cli
      ]);
  };

  flake.homeModules.plasma = {
    pkgs,
    lib,
    ...
  }: {
    xdg.configFile."plasma-notification-mirror/config.ini".text = lib.generators.toINI {} {
      General = {
        mode = "secondary";
        screens = "";
        lifetime_ms = 5000;
        width = 332;
        max_notifications = 5;
        position = "top-right";
        right_margin = 18;
        top_margin = 58;
        gap = 12;
      };
    };

    systemd.user.services.plasma-notification-mirror = {
      Unit = {
        Description = "Mirror Plasma notification popups to additional monitors";
        After = ["graphical-session.target"];
        PartOf = ["graphical-session.target"];
        StartLimitBurst = 3;
        StartLimitIntervalSec = 60;
      };

      Service = {
        Type = "simple";
        ExecStart = "${pkgs.plasma-notification-mirror}/bin/plasma-notification-mirror";
        WorkingDirectory = "%h";
        Restart = "on-failure";
        RestartSec = "2s";
      };

      Install = {
        WantedBy = ["graphical-session.target"];
      };
    };
  };
}
