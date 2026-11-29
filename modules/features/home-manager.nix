{inputs, ...}: {
  flake-file.inputs.home-manager = {
    url = "github:nix-community/home-manager";
    group = "core";
  };

  flake.nixosModules.homeManager = {...}: {
    imports = [
      inputs.home-manager.nixosModules.home-manager
    ];

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "backup";
      sharedModules = [
        inputs.sops-nix.homeManagerModules.sops
        {
          home.stateVersion = "26.11";
          # TODO: remove once home-manager master bumps release.json past 26.11.
          # nixos-unstable already reports 27.05 after the 26.11 branch-off, so
          # the release check warns even though both are tracking master/unstable.
          home.enableNixpkgsReleaseCheck = false;
        }
      ];
    };
  };
}
