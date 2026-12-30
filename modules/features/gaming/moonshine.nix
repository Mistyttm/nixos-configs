{...}: {
  flake.nixosModules.moonshine = {
    lib,
    config,
    pkgs,
    ...
  }: let
    steam = lib.getExe config.programs.steam.package;

    # Steam is single-instance: a running desktop Steam would take over the launch.
    close-desktop-steam = pkgs.writeShellApplication {
      name = "close-desktop-steam";
      runtimeInputs = [pkgs.coreutils pkgs.procps];
      text = ''
        pgrep -x steam > /dev/null || exit 0
        ${steam} -shutdown &> /dev/null || true
        for _ in {1..30}; do
          pgrep -x steam > /dev/null || exit 0
          sleep 1
        done
        echo "Steam did not exit within 30 seconds" >&2
        exit 1
      '';
    };
    pre_command = [[(lib.getExe close-desktop-steam)]];

    # Monado's Vulkan layer segfaults alongside Moonshine's in Steam's container.
    env.NO_ENABLE_TIMELINE_SEMAPHORE = "1";
  in {
    services.moonshine = {
      enable = true;
      user = "misty";

      settings = {
        name = config.networking.hostName;

        application = [
          {
            title = "Steam Big Picture";
            command = [steam "-steamos3" "steam://open/bigpicture"];
            steam_integration = true;
            inherit pre_command env;
          }
        ];

        application_scanner = [
          {
            type = "steam";
            library = "$HOME/.local/share/Steam";
            command = [steam "-steamos3" "-bigpicture" "steam://rungameid/{game_id}"];
            inherit pre_command env;
          }
        ];
      };
    };
  };
}
