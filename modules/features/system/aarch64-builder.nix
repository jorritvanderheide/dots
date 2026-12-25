{
  # Builds for aarch64-linux, babieca's system and images, on nixbuild.net:
  # no host here is aarch64, and its kernel and GNOME Mobile are on no
  # cache (README, "The phone"). The Nix daemon sends such a build there by
  # itself, so `nix build` works as any user, where naming a builder on
  # the command line takes root (trusted-users). Billed by the CPU hour to
  # the account the key belongs to.
  flake.nixosModules.aarch64-builder =
    {
      config,
      ...
    }:
    {
      config = {
        nix = {
          distributedBuilds = true;

          buildMachines = [
            {
              hostName = "eu.nixbuild.net";
              maxJobs = 100;
              sshKey = config.sops.secrets.nixbuild_ssh_key.path;
              system = "aarch64-linux";

              supportedFeatures = [
                "benchmark"
                "big-parallel"
              ];
            }
          ];

          # The builder fetches what cache.nixos.org has itself, instead
          # of taking it from here.
          settings.builders-use-substitutes = true;
        };

        # From nixbuild.net's documentation, so the daemon's first
        # connection has nothing to accept.
        programs.ssh.knownHosts."eu.nixbuild.net".publicKey =
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPIQCZc54poJ8vqawd8TraNryQeJnvH1eLpIDgbiqymM";

        # The account's SSH key there: its private half, the public one
        # registered in nixbuild.net's shell (`ssh-keys add`).
        sops.secrets.nixbuild_ssh_key = { };
      };
    };
}
