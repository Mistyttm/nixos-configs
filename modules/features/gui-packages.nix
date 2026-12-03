{...}: {
  flake.homeModules.gui-packages = {
    lib,
    osConfig,
    pkgs,
    ...
  }: {
    home.packages = with pkgs; [
      libsecret
      slack
      obsidian
      vlc
      # thunderbird-bin
      protonmail-desktop
      libreoffice-qt
      zenity
      libnotify
      teams-for-linux
      python3
      nil
      vesktop
      heroic
      gimp
      qbittorrent
    ];

    # Heroic doesn't read STEAM_EXTRA_COMPAT_TOOLS_PATHS; expose Steam's Nix Protons in its own tools dir.
    xdg.configFile = lib.listToAttrs (map (p: {
        name = "heroic/tools/proton/${lib.getName p}";
        value.source = p.steamcompattool;
      })
      osConfig.programs.steam.extraCompatPackages);
  };
}
