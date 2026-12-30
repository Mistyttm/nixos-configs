{inputs, ...}: {
  # Not following our nixpkgs keeps the packages in cache.manic.systems.
  flake-file.inputs.nib = {
    url = "github:manic-systems/nib";
    group = "tooling";
    excludeFollow = ["nixpkgs"];
  };

  flake.overlays.nib = _final: prev: let
    nibPkgs = inputs.nib.packages.${prev.stdenv.hostPlatform.system};
  in {
    nib = nibPkgs.default;
    nib-zed = nibPkgs.zed-extension;
  };
}
