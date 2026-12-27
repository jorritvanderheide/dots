{
  flake.nixosModules.clavileno-hardware =
    {
      config,
      pkgs,
      ...
    }:
    let
      nvidia = config.boot.kernelPackages.nvidiaPackages.stable;

      inherit (config.boot.kernelPackages) kernel kernelModuleMakeFlags;
      kernelBuild = "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build";

      # The kernel's own btusb with one patch, built alone against the
      # running kernel instead of rebuilding the kernel for it.
      btusb = pkgs.stdenv.mkDerivation {
        inherit (kernel) src version;
        buildFlags = [ "modules" ];
        installTargets = [ "modules_install" ];
        nativeBuildInputs = kernel.moduleBuildDependencies;
        patches = [ ./patches/btusb-barrot-no-extended-scan.patch ];
        pname = "btusb-barrot";

        makeFlags = kernelModuleMakeFlags ++ [
          "-C"
          kernelBuild
          "M=$(PWD)/drivers/bluetooth"
          "INSTALL_MOD_PATH=${placeholder "out"}"
        ];

        # The directory's Makefile builds every Bluetooth driver.
        postPatch = ''
          echo 'obj-m := btusb.o' > drivers/bluetooth/Kbuild
        '';

        # Only the Bluetooth drivers' directory of the kernel's source.
        unpackPhase = ''
          tar -xf $src --strip-components=1 --wildcards '*/drivers/bluetooth/*'
        '';
      };
    in
    {
      # Bluetooth is a USB dongle (USB2.0-BT, Barrot, 33fa:0010). It says it
      # scans the Bluetooth 5 way and resets when asked to: hci0 came and
      # went every three seconds ("command 0x2041 tx timeout"), and no
      # controller connects without a scan. It takes the older commands
      # only when it never got a newer one, so the patch has the kernel
      # scan, connect and advertise the older way. In updates/, which
      # depmod prefers to the kernel's own btusb. Drop it once the kernel
      # has the quirk.
      boot.extraModulePackages = [ btusb ];

      # The ROG Strix B550-I's fan headers, on its Nuvoton chip, which
      # nct6775 drives through ASUS's WMI interface on this board. Not
      # loaded by itself: without it no fan can be set (fan-control.nix).
      # nct6798's fan1 runs the Noctuas on the deshrouded GPU and fan2 the
      # CPU cooler, the only fans in the case; the GPU's own fan header and
      # the board's other headers are empty.
      boot.kernelModules = [ "nct6775" ];

      # The XGIMI Horizon 20 projector offers HDR10, which Steam turns on by
      # itself, whatever its own setting says, and with HDR on NVIDIA's
      # driver rejects every frame gamescope sends it ("Failed to prepare
      # 1-layer flip: Invalid argument"): no picture at all. Known to
      # gamescope as not HDR-capable, Steam can't. Drop it once HDR works
      # on NVIDIA in gamescope.
      environment.etc."gamescope/scripts/xgimi-horizon-20.lua".text = ''
        gamescope.config.known_displays.xgimi_horizon_20 = {
          pretty_name = "XGIMI Horizon 20",
          hdr = {
            supported = false,
            force_enabled = false,
            eotf = gamescope.eotf.gamma22,
          },
          matches = function(display)
            if display.vendor == "XGM" and display.model == "XGIMI TV" then
              return 5000
            end
            return -1
          end,
        }
      '';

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
      # flicker to, and 0003 composites frames with an alpha layer instead of
      # blending them on a hardware plane.
      programs.gamescope.package = pkgs.gamescope.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          ./patches/gamescope-0002-revert-lazy-output-images.patch
          ./patches/gamescope-0003-nvidia-alpha-composition.patch
        ];
      });

      # 3840x2160 at 120 Hz, which the projector offers only on its HDMI 2
      # input with EDID 2.1 and Projector Super Frame on; VRR (40 to 240 Hz)
      # too. On HDMI 1 its EDID prefers 1080p and stops at 4K60, hence -W
      # and -H. It has no 1440p mode, but a game can still render at 1440p
      # (its resolution in Steam), upscaled to this.
      programs.steam.gamescopeSession.args = [
        "-W"
        "3840"
        "-H"
        "2160"
        "-r"
        "120"
      ];

      # The card's power, clocks and temperature, through NVML and NvAPI:
      # LACT's daemon applies these at start and whenever the file changes.
      # Not its fan control, as the GPU's fans are on the board
      # (fan-control.nix).
      services.lact = {
        enable = true;

        settings = {
          daemon = {
            admin_group = "wheel";
            log_level = "info";
          };

          # Keyed by PCI device and subsystem IDs and slot.
          gpus."10DE:2206-1043:87B0-0000:08:00.0" = {
            max_core_clock = 1800;
            min_core_clock = 210;

            # A mild undervolt, to start from: the curve 100 MHz up and
            # the core capped at 1800 MHz (stock boost is about 1900 to
            # 1950), so it reaches its top clock at a lower voltage. A
            # crash or Xid error in a game means too far.
            gpu_clock_offsets."0" = 100;

            # The temperature it throttles at, below the stock 83 °C:
            # Afterburner's temp limit, as a net under the fan curves.
            nvidia_thermal_options.target_temperature = 80;

            # Of its 340 W default: cooler and quieter for a few percent of
            # speed.
            power_cap = 280.0;
          };

          # The current schema, so it never tries to migrate this file,
          # which it can't write.
          version = 7;
        };
      };

      # The board's own Bluetooth, the USB half of its Intel AX200, left the
      # USB bus by itself and didn't come back until a later boot, the
      # controllers gone with it. Switched off whenever it does show up, so
      # that the controllers' bonds are with the dongle alone. Its Wi-Fi
      # half is on PCIe and stays.
      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="8087", ATTR{idProduct}=="0029", ATTR{authorized}="0"
      '';

      # Loads the NVIDIA driver; no X server runs (gamescope draws straight
      # to the display).
      services.xserver.videoDrivers = [ "nvidia" ];

      # A new kernel or NVIDIA driver waits for the next boot. Switched to
      # live, the driver's new libraries meet the old kernel module, and a
      # game started before the reboot fails on the version mismatch. comin
      # then deploys main with `boot` instead of `switch`, and skips
      # testing-clavileno; `nixos-rebuild switch` refuses and says to boot.
      system.switch.inhibitors = {
        kernel = config.boot.kernelPackages.kernel.version;
        nvidia = nvidia.version;
      };
    };
}
