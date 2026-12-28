{
  inputs,
  config,
  ...
}: {
  # Inputs are declared next to the modules that use them (`flake-file.inputs.*`)
  # and rendered to .tack/pins.toml by `nix run .#write-lock`, which also runs
  # `tack update`. There is no flake.lock.
  flake-file.inputs = {
    nixpkgs = {
      url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";
      group = "core";
      patches = [
        # proton-vpn: disable the Python metadata check that fails its build.
        "https://github.com/NixOS/nixpkgs/pull/607213"
        # handbrake: drop an ffmpeg patch already in 8.1.4.
        "https://github.com/NixOS/nixpkgs/pull/607442"
        # flask-session: allow flit-core 4.
        "https://github.com/NixOS/nixpkgs/pull/607713"
      ];
    };

    flake-file = {
      url = "github:denful/flake-file";
      group = "core";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      group = "core";
    };
    import-tree = {
      url = "github:denful/import-tree";
      group = "core";
    };
    nix-wrapper-modules = {
      url = "github:nix-community/nix-wrapper-modules";
      group = "core";
    };
    tack = {
      url = "github:manic-systems/tack";
      group = "core";
    };
  };

  flake-file.tack.package = pkgs: inputs.tack.packages.${pkgs.stdenv.hostPlatform.system}.default;

  flake-file.tack.allFollow = {
    nixpkgs = "nixpkgs";
    flake-parts = "flake-parts";
    home-manager = "home-manager";
    nixpkgs-lib = "nixpkgs";
  };

  # only used by upstream default.nix/shell.nix, never by flake outputs
  flake-file.tack.omitInputs = ["flake-compat"];

  imports = [inputs.flake-file.flakeModules.tack];

  perSystem = {pkgs, ...}: {
    packages.write-tack = config.flake-file.apps.write-tack pkgs;
    packages.write-lock = config.flake-file.apps.write-lock pkgs;
    # the pinned tack, for CI steps like `tack init --resolver`
    packages.tack = config.flake-file.tack.package pkgs;
  };
}
