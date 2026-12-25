{
  inputs,
  ...
}:
{
  flake.nixosConfigurations.rocinante = inputs.nixpkgs.lib.nixosSystem {
    modules =
      (with inputs.self.nixosModules; [
        base
        desktop

        # Desktop
        alerts

        # System
        aarch64-builder
        auto-brightness
        bluetooth
        firmware
        label-printer
        power
        sound
        wifi
        yubikey

        # Dev
        coding-agent
        direnv
        git
        virtualization

        # Research
        notes
        pdf-reader
        zotero

        # Apps
        browser
        editor
        email
        file-sync
        media-player
        messaging
        music-player
        password-manager
        photo-editor
        terminal

        # Hardware
        rocinante-hardware

        # Users
        jorrit
      ])
      ++ [
        (
          { config, ... }:
          {
            my.power.laptop.enable = true;
            my.session.autologinuser = "jorrit";
            networking.hostName = "rocinante";

            my.compositor = {
              outputs = {
                # Laptop screen: the Laptop 13 Pro's panel, 2880x1920, which 1.5 gives the
                # 1920x1280 the previous one had at 1.175.
                "eDP-1" = {
                  scale = 1.5;

                  position._props = {
                    x = 0;
                    y = 0;
                  };

                  # On demand only: always-on VRR makes the panel flicker with
                  # video, as its refresh follows mpv's frame rate down.
                  variable-refresh-rate._props.on-demand = true;
                };

                # Home monitor
                "LG Electronics LG HDR 4K 0x0004C67F" = {
                  focus-at-startup = true;
                  scale = 1.25;
                };

                # PhD office monitor
                "LG Electronics LG HDR 4K 0x00078084" = {
                  focus-at-startup = true;
                  scale = 1.25;
                };

                # Office monitor
                "LG Electronics LG HDR 4K 210MAZVRJG93" = {
                  focus-at-startup = true;
                  scale = 1.25;
                };
              };
            };

            my.offsite-backup = {
              enable = true;

              # The Obsidian vault is backed up on dapple (vault.nix).
              paths = [
                "/persist/home/jorrit/Zotero"
              ];
            };

            # /persist is all that survives the boot-time rollback, and the
            # offsite backup (my.offsite-backup) is its only copy off this disk.
            # The research modules declare what state they need kept but not
            # how; this machine persists it with preservation.
            my.preservation.homeDirectories = config.my.research.statePaths;

            my.research = {
              institution = {
                ezproxyPrefix = "https://login.ru.idm.oclc.org/login?qurl=";
                iconUrl = "https://www.ru.nl/favicon.ico";
                librarySearchUrl = "https://ru.on.worldcat.org/search?queryString={searchTerms}";
                openurlResolver = "https://ru.on.worldcat.org/atoztitles/link";
              };
            };

            # Resolves .local names, to reach the installer ISO as
            # yubinstall.local (README, "Installation").
            services.avahi = {
              enable = true;
              nssmdns4 = true;
            };

            # services.nginx.enable = true;
            system.stateVersion = "26.05";
          }
        )
      ];
  };
}
