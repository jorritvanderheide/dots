{
  inputs,
  ...
}:
{
  # What every host but babieca runs: the core (features/core: disk, boot,
  # secrets and the rest, one module as none of it works alone), Home
  # Manager and the Nix settings, which babieca takes without the core,
  # and the system, shell and backup features every other feature can
  # count on: any of them may declare my.preservation entries, and
  # my.offsite-backup entries, which a host that doesn't enable the backup
  # ignores.
  flake.nixosModules.base =
    {
      config,
      ...
    }:
    {
      imports = with inputs.self.nixosModules; [
        # Before the core, whose substituter comes after these settings'.
        nix-settings

        core
        home-manager

        # System
        comin
        disk-health
        unit-health
        locale
        networking
        ssh
        sudo
        tailscale

        # Services
        offsite-backup

        # Shell
        cli-tools
        shell
      ];

      # shellcheck on every unit's script, preStart and the like, nixpkgs'
      # too: the build fails on a warning, as writeShellApplication's does.
      systemd.enableStrictShellChecks = true;

      # This repository's layout and remote, for the installer.
      yubinstall = {
        hardwareReport = "modules/hosts/${config.networking.hostName}/facter.json";
        nextSteps = "Type the LUKS password on the boots until secure boot is on: the first one with it on binds the TPM, so later boots unlock by themselves. Then restore its data with sudo offsite-restore (README, \"Restoring data\").";
        secrets.deployKey = "codeberg_deploy_key";

        reportCommit = {
          email = "root@yubinstall";
          name = "dots installer";
        };

        repository = {
          pushUrl = "ssh://git@codeberg.org/BW20/dots.git";
          remote = "codeberg";
          url = "https://codeberg.org/BW20/dots.git";

          # Codeberg's published fingerprint is
          # SHA256:mIlxA9k46MmM6qdJOdMnAQpzGxF4WIVVL+fj+wZbw0g.
          knownHosts = "codeberg.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIVIC02vnjFyL+I4RHfvIGNtOgJMe769VTF1VR4EB3ZB";
        };
      };
    };
}
