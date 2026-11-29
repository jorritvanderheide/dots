{
  flake.nixosModules.clavileno-hardware =
    {
      config,
      pkgs,
      ...
    }:
    let
      nvidia = config.boot.kernelPackages.nvidiaPackages.stable;
    in
    {
      # Patch 0005's GBM scanout, off unless asked for (programs.gamescope).
      programs.steam.gamescopeSession.env.GAMESCOPE_NVIDIA_GBM_SCANOUT = "1";

      # Steam's UI in gamescope showed coloured blocks, stale regions and
      # flicker on NVIDIA's drivers, with HDR off too
      # (ValveSoftware/gamescope#1964, #2171, #2455). No gamescope flag
      # avoided it, and Steam without GPU compositing was slow at 4K. What
      # follows is what others carry for it; drop each once its upstream
      # has it.
      hardware.nvidia = {
        # Video memory in one piece, which the display engine needs to scan
        # out gamescope's buffers: Bazzite's for its NVIDIA Gaming Mode
        # (nvidia-deck.conf). The key alone does nothing on current GPUs;
        # the patch, NVIDIA/open-gpu-kernel-modules#1305, makes the driver
        # honour it. A card short on video memory can fail allocations.
        moduleParams.nvidia.NVreg_RegistryDwords = "RMDisableNoncontigAlloc=1";

        # The RTX 3080, on NVIDIA's open kernel modules, which Turing and
        # later cards take. Unfree, so cache.nixos.org doesn't have them:
        # each new kernel or driver builds them here.
        open = true;

        package = nvidia // {
          open = nvidia.open.overrideAttrs (old: {
            patches = (old.patches or [ ]) ++ [ ./patches/nvidia-open-noncontig-alloc.patch ];
          });
        };
      };

      # gamescope with 60plus/SteamOS_Nvidia_Installer's patches, made for
      # 3.17.0: 0002 reverts the lazy output images that #2455 bisects the
      # flicker to, 0003 composites frames with an alpha layer instead of
      # blending them on a hardware plane, and 0005 allocates the scanout
      # images through GBM (GAMESCOPE_NVIDIA_GBM_SCANOUT below).
      programs.gamescope.package = pkgs.gamescope.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          ./patches/gamescope-0002-revert-lazy-output-images.patch
          ./patches/gamescope-0003-nvidia-alpha-composition.patch
          ./patches/gamescope-0005-nvidia-gbm-scanout.patch
        ];
      });

      # Loads the NVIDIA driver; no X server runs (gamescope draws straight
      # to the display).
      services.xserver.videoDrivers = [ "nvidia" ];
    };
}
