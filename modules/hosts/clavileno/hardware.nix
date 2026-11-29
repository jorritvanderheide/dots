{
  flake.nixosModules.clavileno-hardware = {
    # The RTX 3080, on NVIDIA's open kernel modules, which Turing and later
    # cards take. Unfree, so cache.nixos.org doesn't have them: each new
    # kernel or driver builds them here.
    hardware.nvidia.open = true;

    # Steam's UI in gamescope shows coloured blocks and stale regions on
    # NVIDIA's drivers from 580 on, 595 and 615 too, which no gamescope
    # flag avoids (ValveSoftware/gamescope#1964, #2171). #2171 reports
    # that Steam without GPU compositing in its web views doesn't show it.
    # Drop it once a driver fixes that. The rest are nixpkgs' defaults,
    # which a list here replaces.
    programs.steam.gamescopeSession.steamArgs = [
      "-tenfoot"
      "-pipewire-dmabuf"
      "-cef-disable-gpu-compositing"
    ];

    # Loads the NVIDIA driver; no X server runs (gamescope draws straight
    # to the display).
    services.xserver.videoDrivers = [ "nvidia" ];
  };
}
