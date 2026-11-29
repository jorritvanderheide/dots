{
  flake.nixosModules.clavileno-hardware = {
    # The RTX 3080, on NVIDIA's open kernel modules, which Turing and later
    # cards take. Unfree, so cache.nixos.org doesn't have them: each new
    # kernel or driver builds them here.
    hardware.nvidia.open = true;

    # Loads the NVIDIA driver; no X server runs (gamescope draws straight
    # to the display).
    services.xserver.videoDrivers = [ "nvidia" ];
  };
}
