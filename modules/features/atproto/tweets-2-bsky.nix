{self, ...}: {
  flake.nixosModules.tweets-2-bsky-service = {...}: {
    imports = [
      self.nixosModules.tweets-2-bsky
    ];

    lantian.harden.tweets-2-bsky.enable = "jit";

    services.tweets-2-bsky = {
      enable = true;
      # WireGuard only: the first visitor to a fresh dashboard becomes admin.
      settings = {
        HOST = "10.100.0.2";
        PORT = 3006;
      };
    };

    systemd.services.tweets-2-bsky = {
      after = ["wireguard-wg0.service"];
      wants = ["wireguard-wg0.service"];
    };
  };
}
