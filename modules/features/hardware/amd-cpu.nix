{...}: {
  flake.nixosModules.amd-cpu = {...}: {
    # Disable power-profiles-daemon - it conflicts with cpuFreqGovernor and causes lag
    # by forcing "powersave" mode when KDE is set to "balanced"
    services.power-profiles-daemon.enable = false;

    powerManagement = {
      enable = true;
      cpuFreqGovernor = "performance"; # Use performance for desktop - schedutil was being overridden
    };
    boot.kernelParams = [
      "amd_pstate=active" # Changed from 'guided' for better stability under load
      # Stability for PBO + EXPO RAM overclocking:
      "mem_sleep_default=shallow" # Prevent deep memory power states
    ];
    hardware.cpu.amd = {
      updateMicrocode = true;
    };
  };
}
