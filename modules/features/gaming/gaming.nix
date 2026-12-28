{self, ...}: {
  flake.nixosModules.gaming = {pkgs, ...}: {
    imports = [
      self.nixosModules.moonshine
    ];

    environment.systemPackages = with pkgs; [
      dolphin-emu
    ];
  };
}
