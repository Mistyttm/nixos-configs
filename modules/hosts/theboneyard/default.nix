{
  self,
  inputs,
  ...
}: {
  flake.nixosConfigurations.theboneyard = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      self.nixosModules.theboneyardConfiguration
    ];
  };
}
