{...}: {
  flake.homeModules.vrchat = {pkgs, ...}: {
    home.packages = with pkgs; [
      vrcx
      # The self-updater writes to the store, and its failure aborts startup.
      # SIGTERM is only handled with a GUI; without it VRChat's yt-dlp isn't restored.
      (vrcvideocacher.overrideAttrs (old: {
        postPatch =
          (old.postPatch or "")
          + ''
            substituteInPlace VRCVideoCacher/Program.cs \
              --replace-fail "await Updater.CheckForUpdates();" "" \
              --replace-fail "Console.CancelKeyPress += (_, _) => Environment.Exit(0);" "
                Console.CancelKeyPress += (_, _) => Environment.Exit(0);
                if (!LaunchArgs.HasGui)
                  AppDomain.CurrentDomain.SetData(\"sigterm\", System.Runtime.InteropServices.PosixSignalRegistration.Create(
                    System.Runtime.InteropServices.PosixSignal.SIGTERM,
                    ctx => { ctx.Cancel = true; Environment.Exit(0); }));"
          '';
      }))
    ];
  };
}
