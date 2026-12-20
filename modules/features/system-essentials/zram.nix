{...}: {
  flake.nixosModules.zram = {...}: {
    zramSwap = {
      enable = true;
      memoryPercent = 100;
      algorithm = "zstd";
    };
  };
}
