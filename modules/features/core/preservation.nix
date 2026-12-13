{
  inputs,
  lib,
  ...
}:
{
  flake.nixosModules.core =
    {
      config,
      ...
    }:
    let
      cfg = config.my.preservation;
      normalUsers = lib.attrNames (lib.filterAttrs (_: user: user.isNormalUser) config.users.users);

      # Nested paths (those containing a /) need their parent dir created too.
      withParentConfig =
        key:
        map (
          path:
          if lib.hasInfix "/" path then
            {
              ${key} = path;
              configureParent = true;
            }
          else
            path
        );
    in
    {
      imports = [
        inputs.preservation.nixosModules.preservation

        # A short name for the system's list in preservation's own option,
        # which takes a path or an attrset ({ directory; user; mode; ... }).
        (lib.mkAliasOptionModule
          [ "my" "preservation" "systemDirectories" ]
          [ "preservation" "preserveAt" "/persist/system" "directories" ]
        )
      ];

      # Every normal user gets these, under their home.
      options.my.preservation = {
        homeDirectories = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Additional home directories to persist across reboots";
        };

        homeFiles = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Additional home files to persist across reboots";
        };
      };

      config = {
        boot = {
          tmp.cleanOnBoot = lib.mkDefault true;

          initrd.systemd = {
            # Preservation's /etc/machine-id symlink dangles until its target
            # exists, and systemd can't write a fresh ID through a dangling
            # symlink. Without one, dbus-broker refuses to start, and every
            # D-Bus service fails with it. Seeded from the hostname once
            # /persist is mounted ("f" leaves an existing ID alone), before
            # the real root's systemd reads it.
            tmpfiles.settings.machine-id."/sysroot/persist/system/etc/machine-id".f = {
              argument = builtins.substring 0 32 (builtins.hashString "sha256" config.networking.hostName);
              mode = "0444";
            };
          };
        };

        # Every database of whichever services turn PostgreSQL on (Immich)
        # lives here; declared once, so no two services claim it.
        my.preservation.systemDirectories =
          lib.optional config.services.postgresql.enable {
            directory = "/var/lib/postgresql";
            group = "postgres";
            mode = "0750";
            user = "postgres";
          }
          # The same for MariaDB's (Kimai).
          ++ lib.optional config.services.mysql.enable {
            directory = config.services.mysql.dataDir;
            group = "mysql";
            mode = "0700";
            user = "mysql";
          };

        preservation = {
          enable = true;

          preserveAt."/persist" = {
            users = lib.genAttrs normalUsers (_username: {
              files = withParentConfig "file" cfg.homeFiles;

              commonMountOptions = [
                "x-gvfs-hide"
                "x-gdu.hide"
              ];

              directories = [
                "Documents"
                "Downloads"
                "Pictures"
                "Videos"
              ]
              ++ withParentConfig "directory" cfg.homeDirectories;
            });
          };

          preserveAt."/persist/system" = {
            commonMountOptions = [
              "x-gvfs-hide"
              "x-gdu.hide"
            ];

            directories = [
              {
                directory = "/etc/nixos";
                group = "nixos";
                mode = "0775";
              }
              "/var/lib/NetworkManager"
              "/var/log"
              {
                configureParent = true;
                directory = "/var/lib/nixos";
                inInitrd = true;
              }
              "/var/lib/systemd/backlight"
              "/var/lib/systemd/coredump"
              "/var/lib/systemd/timers"
              "/var/lib/systemd/timesync"
            ];

            files = [
              {
                configureParent = true;
                file = "/etc/machine-id";
                how = "symlink";
                inInitrd = true;
              }
              {
                configureParent = true;
                file = "/var/lib/systemd/random-seed";
                how = "symlink";
                inInitrd = true;
              }
            ];
          };
        };

        # Its state in /var/log, which persists: at its default path a reboot
        # forgets when it last ran, and a host that reboots more often than
        # a log's interval never rotates it.
        services.logrotate.extraArgs = [
          "--state"
          "/var/log/logrotate.status"
        ];

        systemd.tmpfiles.rules = [
          "d /persist/home 0755 root root -"
          # A DynamicUser service's state (Prowlarr's, ntfy's) has no fixed
          # owner, so it is persisted 0777. Preservation creates its parent
          # 0755, which would let anyone in. "z" leaves a host without one alone.
          "z /persist/system/var/lib/private 0700 root root -"
        ];

        # Pinned so the installer (yubinstall) can chown /etc/nixos to this
        # GID from the live ISO, where the name "nixos" doesn't resolve.
        users.groups.nixos.gid = 3000;

        # Where the installer clones this repository: the persisted
        # /etc/nixos in preserveAt."/persist/system", which the nixos group
        # may write to.
        yubinstall.checkout = {
          group = "nixos";
          jj = true;
          path = "/persist/system/etc/nixos";
        };
      };
    };
}
