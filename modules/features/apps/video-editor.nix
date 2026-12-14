{ lib, ... }:
{
  flake.nixosModules.video-editor =
    { config, ... }:
    let
      normalUsers = lib.attrNames (lib.filterAttrs (_: user: user.isNormalUser) config.users.users);
    in
    {
      config = {
        home-manager.sharedModules = [
          (
            {
              pkgs,
              ...
            }:
            {
              home.packages = [ pkgs.kdePackages.kdenlive ];
            }
          )
        ];

        my.preservation.homeDirectories = [
          # Custom effects, render presets, title templates and speech models.
          ".local/share/kdenlive"
          # Proxy clips and thumbnails, slow to regenerate from 4K footage.
          ".cache/kdenlive"
        ];

        # Settings and saved layouts. KConfig saves by renaming a new file
        # over the old one, which fails on a bind-mounted file, so these are
        # symlinks instead.
        preservation.preserveAt."/persist".users = lib.genAttrs normalUsers (_username: {
          files =
            map
              (file: {
                inherit file;
                configureParent = true;
                createLinkTarget = true;
                how = "symlink";
              })
              [
                ".config/kdenliverc"
                ".config/kdenlive-layoutsrc"
              ];
        });
      };
    };
}
