{
  flake.nixosModules.music-player =
    { pkgs, ... }:
    {
      config = {
        home-manager.sharedModules = [
          {
            home.packages = [ pkgs.spotify ];
          }
        ];

        # Its login and settings, which the home's rollback would otherwise
        # ask for again at every boot. Not its cache, which it fills again.
        my.preservation.homeDirectories = [
          ".config/spotify"
        ];
      };
    };
}
