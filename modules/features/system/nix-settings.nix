{
  # The Nix daemon's settings. Their own name, as babieca takes them
  # without the core (bundles/base.nix).
  flake.nixosModules.nix-settings =
    { config, ... }:
    {
      config = {
        nixpkgs.config.allowUnfree = true;

        nix = {
          daemonIOSchedClass = "best-effort";
          daemonIOSchedPriority = 7;

          # With the IO class and priority: yields to interactive work under
          # contention, full speed when idle. Preferable to capping
          # max-jobs/cores, which slows builds always.
          daemonCPUSchedPolicy = "batch";

          gc = {
            automatic = true;
            dates = "weekly";
            options = "--delete-older-than 30d";
            persistent = true;
          };

          settings = {
            # trusted-users stays Nix's default, root alone: a trusted user can
            # add unsigned store paths and set root-run build hooks, which makes
            # it root without sudo's password.

            allowed-users = [ "@wheel" ];
            auto-optimise-store = true;
            keep-derivations = true;
            keep-outputs = true;
            min-free = 5 * 1024 * 1024 * 1024;
            warn-dirty = false;

            experimental-features = [
              "nix-command"
              "flakes"
            ];

            # With min-free: opportunistic GC between the weekly runs, so a
            # heavy build day doesn't fill the disk while waiting for Sunday.
            max-free = 15 * 1024 * 1024 * 1024;

            # The nixpkgs this host is built from, which for babieca is a pin
            # of its own.
            nix-path = [ "nixpkgs=${config.nixpkgs.flake.source}" ];

            # Only the official cache here. A trusted key may sign any path,
            # not just its own project's, so each extra cache is added by the
            # module (or host) that actually needs it.
            substituters = [ "https://cache.nixos.org" ];

            trusted-public-keys = [
              "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
            ];
          };
        };
      };
    };
}
