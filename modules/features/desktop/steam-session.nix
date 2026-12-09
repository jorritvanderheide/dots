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
        # mangoapp, for gamescope's --mangoapp.
        environment.systemPackages = [ pkgs.mangohud ];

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

          # In SteamOS mode Steam asks SteamOS which OS branch it's on,
          # every few seconds while its settings are open, and whether the
          # BIOS and the Deck's dock have updates; missing here, each call
          # left a "command not found" in the journal. These answer as
          # Jovian-NixOS's stubs do: branch main, no updates. In Steam's
          # environment, where /usr/bin is these packages'.
          extraPackages = [
            (pkgs.writeShellScriptBin "steamos-select-branch" ''
              # -c: the current branch, -l: the branches there are. To
              # switch to one, given by name, there's nothing to do.
              case "''${1-}" in
                -c | -l) echo main ;;
              esac
            '')
            (pkgs.writeTextFile {
              destination = "/bin/steamos-polkit-helpers/jupiter-biosupdate";
              executable = true;
              name = "jupiter-biosupdate";

              text = ''
                #!${pkgs.runtimeShell}
                exit 0
              '';
            })
            # 7: no update available.
            (pkgs.writeTextFile {
              destination = "/bin/steamos-polkit-helpers/jupiter-dock-updater";
              executable = true;
              name = "jupiter-dock-updater";

              text = ''
                #!${pkgs.runtimeShell}
                exit 7
              '';
            })
          ];

          gamescopeSession = {
            enable = true;

            # The Performance Overlay in Steam's quick access menu: gamescope
            # starts MangoHud's mangoapp, found on PATH, and gives Steam the
            # file it writes the chosen level to.
            args = [ "--mangoapp" ];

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
