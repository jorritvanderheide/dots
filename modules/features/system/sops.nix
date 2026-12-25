{
  inputs,
  ...
}:
{
  # sops-nix without what the core adds to it (core/secrets.nix): babieca,
  # whose key isn't on /persist and whose users are mutable, takes this
  # alone.
  flake.nixosModules.sops =
    {
      config,
      ...
    }:
    {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      # sops-install-secrets isn't on cache.nixos.org but is on
      # nix-community's: each host substitutes it from there, with this
      # key.
      nix.settings = {
        substituters = [ "https://nix-community.cachix.org" ];
        trusted-public-keys = [ "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=" ];
      };

      sops = {
        gnupg.sshKeyPaths = [ ];

        # Only the host's own age key (age.keyFile), not the SSH host key
        # sops-nix would otherwise also try, which is itself one of the
        # secrets (ssh-server.nix).
        age.sshKeyPaths = [ ];

        # Each host has a file of its own, so one host's key can't open the
        # other's secrets. A copy of just the file: a path into the flake
        # would bring the whole source along, changed by every commit.
        defaultSopsFile = builtins.path {
          name = "secrets.yaml";
          path = inputs.self + "/secrets/${config.networking.hostName}.yaml";
        };
      };
    };
}
