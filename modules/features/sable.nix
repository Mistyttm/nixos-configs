{inputs, ...}: {
  # GitHub mirror of git.sable.moe/SableClient/sable-next; its flake builds against our nixpkgs via tack allFollow.
  flake-file.inputs.sable-next = {
    url = "github:SableClient/sable-next";
    group = "desktop";
  };

  flake.homeModules.sable = {pkgs, ...}: {
    home.packages = [
      inputs.sable-next.packages.${pkgs.stdenv.hostPlatform.system}.sable-desktop
    ];
  };
}
