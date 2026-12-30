{...}: {
  flake.nixosModules.questRouter = {...}: {
    networking = {
      networkmanager.ensureProfiles.profiles.quest-router = {
        connection = {
          id = "quest-router";
          type = "ethernet";
          interface-name = "enp12s0";
          autoconnect-priority = 10;
        };
        ipv4 = {
          method = "shared";
          address1 = "10.77.0.1/24";
        };
        ipv6.method = "disabled";
      };

      # NetworkManager's own forwarding rules can lose to Docker's FORWARD drop policy.
      nat = {
        enable = true;
        internalInterfaces = ["enp12s0"];
        externalInterface = "wlp13s0";
      };

      firewall.interfaces.enp12s0 = {
        allowedTCPPorts = [53];
        allowedUDPPorts = [53 67];
      };
    };
  };
}
