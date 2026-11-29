{
  flake.nixosModules.clavileno-hardware = {
    # The RTX 3080, on NVIDIA's open kernel modules, which Turing and later
    # cards take. Unfree, so cache.nixos.org doesn't have them: each new
    # kernel or driver builds them here.
    hardware.nvidia.open = true;

    programs.steam.gamescopeSession = {
      # Renders at 1440p and upscales to the 4K screen: Steam's UI
      # composites on the CPU without GPU compositing (steamArgs), which
      # at 4K is sluggish.
      args = [
        "-w"
        "2560"
        "-h"
        "1440"
      ];

      # Steam's UI in gamescope shows coloured blocks and stale regions on
      # NVIDIA's drivers from 580 on, 595 and 615 too, with HDR off as
      # well, which no gamescope flag avoids (ValveSoftware/gamescope#1964,
      # #2171). Without GPU compositing in Steam's web views it doesn't.
      # Drop both once a driver fixes that. The rest are nixpkgs' defaults,
      # which a list here replaces.
      steamArgs = [
        "-tenfoot"
        "-pipewire-dmabuf"
        "-cef-disable-gpu-compositing"
      ];
    };

    # Loads the NVIDIA driver; no X server runs (gamescope draws straight
    # to the display).
    services.xserver.videoDrivers = [ "nvidia" ];
  };
}
