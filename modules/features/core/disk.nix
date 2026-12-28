{
  inputs,
  ...
}:
{
  flake.nixosModules.core =
    {
      config,
      ...
    }:
    {
      # yubinstall's options, which the core reads: the main disk, here and
      # in zfs.nix, and the LUKS password's key and file.
      imports = [
        inputs.disko.nixosModules.disko
        inputs.yubinstall.nixosModules.default
      ];

      config = {
        disko.devices.disk.main = {
          inherit (config.yubinstall.mainDisk) device;
          type = "disk";

          content = {
            type = "gpt";

            partitions = {
              ESP = {
                size = "2G";
                type = "EF00";

                content = {
                  format = "vfat";
                  mountpoint = "/boot";
                  type = "filesystem";

                  # Mounted when something uses it, such as a deploy
                  # writing its boot entries, and let go two minutes
                  # after: FAT doesn't take a power cut while mounted, and
                  # one that then fails its check or its mount would fail
                  # every boot, with no root shell to mend it from. This
                  # way it only fails what uses it, after ten seconds
                  # rather than systemd's minute and a half. nofail, as a
                  # switch from a system that has it mounted can't set
                  # this up over the mount, and without it that fails
                  # local-fs.target and so the running system (seen on
                  # rocinante, 2026-12-28): it stays mounted until the
                  # next boot instead.
                  mountOptions = [
                    "noauto"
                    "nofail"
                    "umask=0077"
                    "x-systemd.automount"
                    "x-systemd.device-timeout=10s"
                    "x-systemd.idle-timeout=2min"
                    "x-systemd.mount-timeout=10s"
                  ];
                };
              };

              luks = {
                size = "100%";

                content = {
                  name = "crypted";
                  type = "luks";

                  content = {
                    pool = "zroot";
                    type = "zfs";
                  };

                  # Written by the installer (yubinstall), decrypted from the
                  # host's secrets, right before disko runs; nothing else
                  # creates this file.
                  passwordFile = config.yubinstall.secrets.luksKeyFile;

                  settings = {
                    allowDiscards = true;
                    crypttabExtraOpts = [ "tpm2-device=auto" ];
                  };
                };
              };
            };
          };
        };
      };
    };
}
