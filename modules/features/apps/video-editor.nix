{
  flake.nixosModules.video-editor = {
    config = {
      home-manager.sharedModules = [
        (
          {
            pkgs,
            ...
          }:
          {
            home.packages = [ pkgs.filmcraft ];
          }
        )
      ];

      # FilmCraft's data directory, the only place it keeps its own state.
      # Projects are .fcproj files wherever they're saved.
      my.preservation.homeDirectories = [ ".local/share/filmcraft" ];
    };
  };
}
