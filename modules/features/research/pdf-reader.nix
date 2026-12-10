{
  flake.nixosModules.pdf-reader = {
    config = {
      home-manager.sharedModules = [
        (
          {
            pkgs,
            ...
          }:
          {
            home.packages = [ pkgs.papers ];

            xdg.mimeApps.defaultApplications = {
              "application/pdf" = "org.gnome.Papers.desktop";
            };
          }
        )
      ];

      my.research.statePaths = [
        # GVfs metadata, where Papers keeps the last page and zoom of each
        # document. Annotations it writes into the PDF itself.
        ".local/share/gvfs-metadata"
      ];
    };
  };
}
