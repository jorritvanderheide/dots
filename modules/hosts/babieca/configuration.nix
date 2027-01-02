{
  inputs,
  ...
}:
{
  # The Fairphone 5, without the base bundle: its core is ZFS on LUKS
  # behind secure boot and a TPM, and the phone has no TPM, boots through
  # U-Boot and keeps one ext4 root on its userdata partition
  # (nixos-fairphone-fp5's hardware module). It takes what doesn't count
  # on that core: Home Manager, the Nix settings, sops, comin and the
  # shell.
  flake.nixosConfigurations.babieca = inputs.nixpkgs-babieca.lib.nixosSystem {
    modules = [
      inputs.nixos-fairphone-fp5.nixosModules.gnome-mobile
      inputs.weinig-shell.nixosModules.default
    ]
    ++ (with inputs.self.nixosModules; [
      home-manager
      nix-settings

      # The features' lists of what to keep across reboots, which nothing
      # reads here: the root isn't wiped.
      preservation-options

      # With the phone's own key (sops.age.keyFile, below).
      sops

      # System
      comin
      locale
      ssh-server
      sudo

      # Shell
      cli-tools
      shell
    ])
    ++ [
      (
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          inherit (inputs.self.lib.site) user;

          # As the kernel names it, for unl0kr to wait for and for Weinig
          # to switch off with the screen.
          touchscreen = "Goodix Berlin Capacitive TouchScreen";
        in
        {
          home-manager.users.${user}.home.stateVersion = "26.11";
          my.ssh-server.allowedUsers = [ user ];
          networking.hostName = "babieca";
          system.stateVersion = "26.11";

          # The root is in LUKS, a phone being what gets lost: the image's
          # root partition is encrypted before it is flashed (README, "The
          # phone"), with a passphrase typed at each boot on unl0kr, an
          # on-screen keyboard. The filesystem inside keeps its label, so
          # the hardware module still finds the root.
          boot.initrd = {
            # unl0kr's module asks for a PC's input drivers, which this
            # kernel doesn't have either.
            availableKernelModules = lib.genAttrs [
              "i2c-designware-core"
              "i2c-designware-platform"
              "i2c-hid-acpi"
              "psmouse"
              "usbtouchscreen"
            ] (_: lib.mkForce false);

            # What this kernel has of NixOS's list, the rest of which it
            # would fail to find; its ciphers are built in.
            luks.cryptoModules = [
              "af_alg"
              "algif_hash"
              "algif_skcipher"
            ];

            luks.devices.root = {
              device = "/dev/disk/by-partlabel/nixos";

              # Five minutes for the passphrase, then off: a phone that
              # was turned on in a pocket doesn't sit at the prompt with
              # its screen on until the battery is empty.
              timeout = 300;
            };

            # The passphrase is asked for before the panel and the
            # touchscreen are there (they take two and a half seconds), and
            # unl0kr gives up at once without them. These make both a unit
            # it can wait for.
            services.udev.rules = ''
              SUBSYSTEM=="graphics", KERNEL=="fb0", TAG+="systemd"
              SUBSYSTEM=="input", KERNEL=="event*", ATTRS{name}=="${touchscreen}", TAG+="systemd", ENV{SYSTEMD_ALIAS}+="/dev/input/touchscreen"
            '';

            systemd.paths.unl0kr-agent = rec {
              wants = after;

              after = [
                "dev-fb0.device"
                "dev-input-touchscreen.device"
              ];
            };

            unl0kr = {
              enable = true;

              # Through the panel's own driver: on its framebuffer the
              # keyboard only redrew when it closed.
              settings.general.backend = "drm";
            };
          };

          # A quiet boot, and no text between the greeter and the session,
          # where the screen's console shows for a moment: the kernel's
          # errors went to it, and systemd's status. Only what is critical
          # goes there now, and its cursor is hidden. After the Fairphone
          # module's own `loglevel=4`, as the last of those is the one.
          # No Plymouth: it takes the screen, and unl0kr, which the
          # passphrase is typed on, needs it (NixOS warns of the two).
          boot.kernelParams = lib.mkOrder 1600 [
            "quiet"
            "loglevel=3"
            "systemd.show_status=false"
            "rd.systemd.show_status=false"
            "udev.log_level=3"
            "rd.udev.log_level=3"
            "vt.global_cursor_default=0"
          ];

          # The root is only there once the passphrase is in, so no limit of
          # its own on waiting for it, where systemd's is a minute and a
          # half. The prompt's five minutes (boot.initrd.luks, above) are
          # the limit.
          fileSystems."/".options = [ "x-systemd.device-timeout=0" ];

          hardware.fairphone5 = {
            enable = true;

            # The reader in the power button: a finger enrolled with
            # `fprintd-enroll` unlocks Weinig's lock screen. Not for sudo, and
            # not for logging in, which takes the PIN.
            fingerprint.enable = true;
          };

          # A failed try is routine here, so only the last one is reported
          # (comin.nix).
          my.comin.reportRetries = false;

          networking.networkmanager.dispatcherScripts = [
            {
              source = pkgs.writeShellScript "comin-metered" ''
                case "$2" in
                  up | down | connectivity-change)
                    ${lib.getExe' pkgs.systemd "systemctl"} start --no-block comin-metered.service
                    ;;
                esac
              '';
            }
          ];

          nix.settings = {
            substituters = [ "https://cache.bw20.nl" ];

            # NixOS marks the system itself and a few small parts of it as
            # not worth downloading, to be built where they are used. Here
            # nothing is built (max-jobs), so those come from the cache
            # too.
            always-allow-substitutes = true;

            # dapple's cache (nix-cache.nix), which builds this system from
            # main, and from testing-babieca for a trial: the kernel, GNOME
            # Mobile and Weinig's niri are on no other.
            # Only on the tailnet, so elsewhere Nix gives up on it after a
            # few seconds.
            connect-timeout = 5;

            # Nothing is built here: what no cache has yet fails at once,
            # instead of the phone compiling its kernel for hours when
            # comin is ahead of dapple. By hand, root can still build with
            # `--option max-jobs 4`.
            max-jobs = 0;

            # Nix remembers for an hour that a cache didn't have a path.
            # comin, asking every ten minutes from before dapple had built a
            # commit, still didn't see it an hour after. Not remembered
            # here, so each try asks.
            narinfo-cache-negative-ttl = 0;

            # The cache's key, which Harmonia signs what it serves with, also
            # what the aarch64 builder built for it. A trusted key may sign
            # any path, so this trusts dapple as much as cache.nixos.org.
            trusted-public-keys = [ "cache.bw20.nl-1:kiW0e/GZf1s0tm3UaPIIcQjrLHU2tDWaVmnPCykTp9U=" ];
          };

          nixpkgs.config = {
            # Chatty, GNOME Mobile's SMS app, links olm for its Matrix
            # chats, which nixpkgs marks insecure. Unused as long as no
            # Matrix account is added there. Drop when Chatty builds
            # without it.
            permittedInsecurePackages = [ "olm-3.2.16" ];
          };

          # The hardware module's libcamera, which knows the phone's sensors,
          # goes to PipeWire alone (services.pipewire, below): that is what
          # opens the cameras. As everyone's libcamera it changed PipeWire for
          # all of nixpkgs, and with it ffmpeg, GTK and WebKitGTK, which then
          # built from source on each nixpkgs update. The first overlay runs
          # before the module's and keeps nixpkgs' own; the second runs after
          # it and puts that back.
          nixpkgs.overlays = lib.mkMerge [
            (lib.mkBefore [
              (_final: prev: {
                libcamera-nixpkgs = prev.libcamera;
              })
            ])

            (lib.mkAfter [
              (_final: prev: {
                libcamera = prev.libcamera-nixpkgs;
                libcamera-fairphone-fp5 = prev.libcamera;
              })
            ])
          ];

          programs.weinig = {
            enable = true;
            form = "phone";
            wallpaper.plain = true;

            # A phone is put down sooner than a laptop is left: locked and
            # dark after a minute. The lock screen has the keys for a PIN, and
            # takes a finger on the reader as well.
            idle = {
              lockAfter = 60;
              screenOffAfter = 60;

              # Never asleep by itself: its sleep is a deep one, with Wi-Fi
              # down, so a message would wait for the next touch. What that
              # costs the battery is still to be measured.
              suspendAfter = null;
            };

            # Its patched niri, which has the gestures on the line: up is
            # home, up and a pause the overview, along it the app next to
            # this one. Without this it is nixpkgs' own, and the line does
            # nothing.
            niri.patches = true;

            # The scale niri picks for this panel by itself, said here, as
            # the width of the windows below is worked out from it.
            niri.settings.output = [
              {
                inherit (config.programs.weinig.phone.screen) scale;
                _args = [ "DSI-1" ];
              }
            ];

            phone = {
              # Off with the screen, or a touch in a pocket wakes it.
              inherit touchscreen;

              # A lit tile, a switch and the filled part of a level take one
              # colour from the wallpaper. Everything else stays grey.
              accent = "wallpaper";

              # The camera's hole, which the status bar is as tall as.
              cutout = 44;

              # The shell's own, in place of squeekboard: it knows its own
              # height and slides with the rest of the shell.
              keyboard.kind = "shell";

              # Held for half a second, the power key brings that menu, and a
              # press of it turns the screen off and on as it is let go.
              powerHold = true;

              # And the middle of the power key, under them: the power menu
              # comes in beside it. Measured as the volume keys below are.
              powerKey = 0.455;

              # The panel, held upright: every window is as wide, also
              # one that asks for a width of its own.
              screen = {
                scale = 2.75;
                width = 1224;
              };

              # Logged in by itself once the disk is unlocked, with the lock
              # screen up: the PIN is typed there, not on the greeter.
              startsLocked = true;

              # Where the middle of the two volume keys is against the screen,
              # from its top: the volume's level comes in beside them.
              # Measured on Fairphone's picture of the phone from the front,
              # where the keys stick out of its side: the two volume keys
              # from 0.14 to 0.31 of the screen's height, the power key
              # from 0.41 to 0.51. The level sits a little over the middle of
              # the volume keys, where it looks level with them.
              volumeKeys = 0.222;
            };

            # What the shade switches: Weinig's four, and one for the next
            # wallpaper, which shares a wide tile's place with dark mode so
            # that they stay two rows.
            phone.shade.tiles = [
              {
                what = "wifi";
                wide = true;
              }
              {
                what = "bluetooth";
                wide = true;
              }
              {
                what = "keepAwake";
                wide = true;
              }
              { what = "darkMode"; }
              { what = "wallpaper"; }
            ];

            # GNOME's keyring, which GNOME Mobile's module brings and logging
            # in unlocks with the PIN, rather than Weinig's oo7 beside it.
            system.keyring.enable = false;

            # Round icons, for apps and for the shell's own icons of them,
            # in the launcher and on home.
            theme.apps.icons = {
              name = "Tela-circle";
              package = pkgs.tela-circle-icon-theme;
            };

            # How round the screen's own corners are, 135 of its pixels: an
            # app ends in corners as round, and so does a window in the
            # overview. Cards and tiles keep the shell's own radius.
            theme.sizes.screenRadius = 49;

            # The folder itself, as on the desktops: what is in it is home's
            # wallpaper, the picture as it is rather than as a dot matrix.
            # Only by hand does it change, as on any phone of Weinig's.
            wallpaper.directory = "${config.users.users.${user}.home}/Pictures/Wallpapers";
          };

          # Four hours of tries, where the other hosts get half an hour
          # (comin.nix): a try fails until dapple has built the commit,
          # which takes hours when a pin moved, and right after the phone
          # wakes, before it reaches the cache.
          services.comin.buildAttemptsLimit = 24;

          # niri is the session, which Weinig's greeter starts once the PIN
          # is in. Weinig is its shell in the form of a phone: a status bar,
          # which the shade with what is switched and the notifications
          # comes down from, and the line along the bottom. What makes that
          # a phone's session is Weinig's module's: niri's config, the power
          # button, the on-screen keyboard. Here is what this phone is.
          # GNOME Mobile's module brings GDM, which would fight Weinig's
          # greeter over the screen. Its session is still installed, with
          # nothing left that starts it.
          services.displayManager.gdm.enable = lib.mkForce false;

          # WirePlumber too: it finds the cameras, through the libcamera
          # plugin of the PipeWire it is built with.
          services.pipewire = {
            package = pkgs.pipewire.override { libcamera = pkgs.libcamera-fairphone-fp5; };
            wireplumber.package = pkgs.wireplumber.override { pipewire = config.services.pipewire.package; };
          };

          # Joining is by hand, once (README, "A new host").
          services.tailscale = {
            enable = true;
            openFirewall = true;
          };

          # The phone's own age key, made on it (README, "The phone"). On
          # the root, so as safe as its passphrase.
          sops.age.keyFile = "/var/lib/sops/age.key";

          # What gets flashed to the boot slot, next to the disk image in
          # system.build.image (README, "The phone").
          system.build.ubootImage = inputs.nixos-fairphone-fp5.lib.mkUbootImage pkgs;

          # No deploys over mobile data, where a system can be gigabytes:
          # comin is suspended while NetworkManager calls the connection
          # metered (mobile data by default, a network marked so in the
          # settings) and resumed when it no longer does. Run when comin
          # starts, which forgets a suspension, and at each change of
          # connection (the dispatcher script). comin still fetches the
          # commits; it doesn't build or deploy them.
          systemd.services.comin-metered = {
            after = [ "comin.service" ];
            description = "Suspend comin on a metered connection";
            serviceConfig.Type = "oneshot";
            wantedBy = [ "comin.service" ];

            path = [
              config.services.comin.package
              pkgs.networkmanager
            ];

            # A few tries: comin's socket comes a moment after its unit. comin
            # refuses to resume what isn't suspended, and the other way
            # round, which is the state asked for.
            script = ''
              action=resume
              if [[ "$(nmcli -g METERED general)" == yes* ]]; then
                action=suspend
              fi
              for _ in {1..10}; do
                if out="$(comin "$action" 2>&1)" || [[ "$out" == *"suspended"* ]]; then
                  exit 0
                fi
                sleep 1
              done
              exit 1
            '';
          };

          users.users.${user} = {
            isNormalUser = true;
            openssh.authorizedKeys.keys = inputs.self.lib.authorizedKeys;
            shell = pkgs.fish;

            extraGroups = [
              "networkmanager"
              "video"
              "wheel"
            ];

            # Only until the first login, where `passwd` replaces it: users
            # are mutable here, so a rebuild leaves the new one alone, and
            # the PIN is set on the phone. Digits, as the greeter has keys
            # for nothing else. Not a hash from sops like the other hosts'
            # users.
            initialPassword = "000000";
          };
        }
      )
    ];
  };
}
