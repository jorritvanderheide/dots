{
  lib,
  ...
}:
{
  # A console: Steam's Big Picture in gamescope, logged in at boot, with no
  # desktop behind it.
  flake.nixosModules.steam-session =
    { config, pkgs, ... }:
    let
      cfg = config.my.steam-session;

      # On PATH from programs.steam.gamescopeSession; greetd sources
      # /etc/profile before it runs a command. Its output goes to the
      # journal (`journalctl -t steam-gamescope`), which the systemd-journal
      # group reads, and not to the tty, where nobody sees it under
      # gamescope.
      session = {
        inherit (cfg) user;
        command = "systemd-cat --identifier=steam-gamescope steam-gamescope";
      };
    in
    {
      options.my.steam-session.user = lib.mkOption {
        type = lib.types.str;
        description = "The user Steam runs as, logged in at boot.";
      };

      config = {
        # The library, Steam's login and settings, and the saves and
        # settings of games that keep them outside Steam Cloud, which go
        # under .local/share or .config. A game that writes elsewhere in the
        # home loses it at the next boot.
        preservation.preserveAt."/persist".users.${cfg.user}.directories = [
          ".config"
          ".steam"
          {
            configureParent = true;
            directory = ".local/share";
          }
        ];

        programs.steam = {
          enable = true;

          # GloriousEggroll's Proton, with fixes Valve's doesn't have yet,
          # such as codecs for some games' video cutscenes. Chosen per game
          # in its Properties, under Compatibility.
          extraCompatPackages = [ pkgs.proton-ge-bin ];

          gamescopeSession = {
            enable = true;

            # SteamOS mode, as on a Steam Deck: Steam's settings get the
            # Bluetooth page, so a controller pairs from the couch.
            # -gamepadui replaces nixpkgs' default -tenfoot.
            steamArgs = [
              "-gamepadui"
              "-steamos3"
              "-pipewire-dmabuf"
            ];
          };
        };

        # initial_session logs in once, at boot. When Steam exits (its own
        # "Exit Big Picture", or a crash) greetd falls back to
        # default_session, which starts it again, so no login screen ever
        # shows.
        services.greetd = {
          enable = true;

          settings = {
            default_session = session;
            initial_session = session;
          };
        };
      };
    };
}
