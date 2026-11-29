_: {
  flake.nixosModules.core =
    {
      config,
      lib,
      ...
    }:
    {
      fileSystems."/persist".neededForBoot = true;
      services.zfs.autoScrub.enable = true;

      boot = {
        supportedFilesystems = [ "zfs" ];

        # The root starts empty on every boot; preservation brings back what
        # is declared, from /persist.
        initrd.systemd.services.rollback = {
          before = [ "sysroot.mount" ];
          description = "Rollback ZFS root subvolume to pristine state";
          path = [ config.boot.zfs.package ];
          serviceConfig.Type = "oneshot";
          unitConfig.DefaultDependencies = "no";
          wantedBy = [ "initrd.target" ];

          after = [
            "systemd-cryptsetup@crypted.service"
            "zfs-import-zroot.service"
          ];

          script = ''
            zfs rollback -r zroot/root@empty
          '';
        };

        # The import tries for about a minute, from when the initrd starts.
        # After the unlock, so a slow LUKS password doesn't time it out, and
        # only from /dev/mapper, where the unlocked disks are (crypted, in
        # disk.nix; zmedia-crypt, in media-library.nix): searching every disk
        # by ID, another one carrying a pool named zroot could be imported in
        # place of the real one, while the TPM still unlocks the real disk.
        initrd.systemd.services.zfs-import-zroot = {
          after = [ "systemd-cryptsetup@crypted.service" ];
          wants = [ "systemd-cryptsetup@crypted.service" ];
        };

        # No nohibernate here: NixOS's ZFS module adds it, as
        # boot.zfs.allowHibernation is off. That suits these hosts anyway:
        # their only swap is zram (kernel.nix), which can't hold a
        # hibernation image. Suspend-to-RAM is unaffected.
        kernelParams =
          let
            facterReport = config.hardware.facter.report;
            memoryBytes = (builtins.head (builtins.head facterReport.hardware.memory).resources).range;
            # ZFS's ARC defaults to using up to ~half of RAM, which starves
            # everything else under memory pressure: the browser and editor
            # on a laptop, the databases and media services on a server. A
            # quarter is a safer cap.
            arcMaxBytes = memoryBytes / 4;
          in
          [
            "zfs.zfs_arc_max=${toString arcMaxBytes}"
          ];

        zfs = {
          devNodes = "/dev/mapper";
          requestEncryptionCredentials = false;

          # The default below stateVersion 26.11, set so a stateVersion bump
          # doesn't turn it off by surprise: a pool last imported under
          # another host ID, such as the installer ISO's, would then stop the
          # boot. Set it to false (leaving it out keeps it on, at stateVersion
          # 26.05) once a rehearsed install shows the first boot imports without
          # it: the installer (yubinstall) exports the pools after installing.
          forceImportRoot = true;
        };
      };

      disko.devices.zpool.zroot =
        let
          diskInfo = config.yubinstall.mainDisk.info;
          diskSizeResource = builtins.head (builtins.filter (r: r.type == "size") diskInfo.resources);
          diskSize = builtins.floor (
            (diskSizeResource.value_1 * diskSizeResource.value_2) / (1024 * 1024 * 1024)
          );
        in
        {
          type = "zpool";

          datasets = {
            nix = {
              mountpoint = "/nix";
              postCreateHook = "zfs snapshot zroot/nix@empty";
              type = "zfs_fs";

              options = {
                atime = "off";
                canmount = "on";
                "com.sun:auto-snapshot" = "false";
                mountpoint = "legacy";
              };
            };

            persist = {
              mountpoint = "/persist";
              type = "zfs_fs";

              options = {
                "com.sun:auto-snapshot" = "false";
                mountpoint = "legacy";
              };
            };

            reserved = {
              type = "zfs_fs";

              options = {
                canmount = "off";
                mountpoint = "none";

                # Without a hardware report (facter.nix), only while the
                # installer reads a new host's settings: disko's layout is
                # built for any option, and the size comes from the report.
                reservation =
                  lib.mkIf (config.hardware.facter.reportPath != null)
                    "${toString (builtins.ceil (diskSize * 0.05))}G";
              };
            };

            root = {
              mountpoint = "/";
              postCreateHook = "zfs snapshot zroot/root@empty";
              type = "zfs_fs";

              options = {
                "com.sun:auto-snapshot" = "false";
                mountpoint = "legacy";
              };
            };
          };

          options = {
            ashift = "12";
            autotrim = "on";
          };

          rootFsOptions = {
            acltype = "posixacl";
            canmount = "off";
            checksum = "fletcher4";
            "com.sun:auto-snapshot" = "false";
            compression = "zstd";
            dnodesize = "auto";
            mountpoint = "none";
            normalization = "formD";
            relatime = "on";
            xattr = "sa";
          };
        };

      # ZFS needs a stable, unique-enough hostId to refuse importing a pool
      # that wasn't cleanly exported (guards against two hosts touching the
      # same disk). Deriving it from the hostname keeps it reproducible from
      # the flake instead of a one-off value generated by hand at install time.
      networking.hostId = builtins.substring 0 8 (builtins.hashString "md5" config.networking.hostName);

      services.sanoid = {
        enable = true;

        datasets."zroot/persist" = {
          autoprune = true;
          autosnap = true;
          daily = 30;
          hourly = 24;
          yearly = 2;

          # A laptop that's off or asleep for stretches doesn't take snapshots
          # on a reliable cadence, so a few monthlies can leave a month away
          # with almost no coverage. Snapshots are cheap (incremental), so keep
          # deep history instead.
          monthly = 12;
        };
      };

      # The pool's disks (ID_FS_TYPE zfs_member, labelled with the pool's
      # name) would show in Nautilus as a volume it can't mount; ZFS mounts
      # them itself.
      services.udev.extraRules = ''
        SUBSYSTEM=="block", ENV{ID_FS_TYPE}=="zfs_member", ENV{UDISKS_IGNORE}="1"
      '';
    };
}
