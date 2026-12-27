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
        in
        {
          environment.etc."niri/config.kdl".source = ./niri.kdl;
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
              SUBSYSTEM=="input", KERNEL=="event*", ATTRS{name}=="Goodix Berlin Capacitive TouchScreen", TAG+="systemd", ENV{SYSTEMD_ALIAS}+="/dev/input/touchscreen"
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

          environment.systemPackages = [
            # What the shell will do itself, and doesn't yet: an app that has
            # had the screen for three seconds moves to
            # the start of the row, so that the row is in the order of use, the
            # last used on the left: not at once, so that going back and
            # forth along the bottom edge finds the apps where they were.
            (pkgs.writeShellScriptBin "niri-follow" ''
              pending=
              niri msg event-stream | while read -r line; do
                case "$line" in
                  "Overview toggled: true")
                    [[ -n "$pending" ]] && kill "$pending" 2>/dev/null
                    ;;
                  "Window focus changed: Some("*)
                    [[ -n "$pending" ]] && kill "$pending" 2>/dev/null
                    (
                      sleep 3
                      niri msg overview-state | grep -q closed && niri msg action move-column-to-first
                    ) &
                    pending=$!
                    ;;
                esac
              done
            '')

            # The power button under niri: the screen locked and off, and on
            # again, and the touchscreen with it, or a touch would wake the
            # screen in a pocket. niri turns the screen on at any key press,
            # this one too, before the bind runs, and doesn't say which state
            # it is in, so a file remembers that this turned it off. Locked,
            # the press is always the one that wakes it, as the screen may
            # have gone off by being idle, which leaves no file: from the
            # lock screen it goes dark again by itself, after that minute.
            # It goes dark by the lock's wave to black, which takes most of a
            # second, and is off before it locks, which niri does as well
            # with the screen off, so that the lock screen is first seen when
            # it comes back on.
            (pkgs.writeShellScriptBin "screen-toggle" ''
              off="$XDG_RUNTIME_DIR/screen-off"
              for name in /sys/class/input/input*/name; do
                if [[ "$(<"$name")" == "Goodix Berlin Capacitive TouchScreen" ]]; then
                  touch="''${name%name}inhibited"
                fi
              done
              if [[ -e "$off" ]] || systemctl --user --quiet is-active weinig-lock; then
                rm -f "$off"
                # Off first, also when it is on: after a sleep it has been
                # seen to say it is on and report no touch, until this.
                echo 1 > "$touch"
                echo 0 > "$touch"
                # The lock screen went dark with the screen, and comes back
                # in its wave.
                weinig lock-wake || true
              else
                : > "$off"
                echo 1 > "$touch"
                weinig lock-session --dark &
                sleep 1
                niri msg action power-off-monitors
              fi
            '')
            pkgs.squeekboard
          ];

          # The root is only there once the passphrase is in, so no limit of
          # its own on waiting for it, where systemd's is a minute and a
          # half. The prompt's five minutes (boot.initrd.luks, above) are
          # the limit.
          fileSystems."/".options = [ "x-systemd.device-timeout=0" ];

          hardware.fairphone5 = {
            enable = true;

            # The reader in the power button, for GNOME's lock screen once a
            # finger is enrolled (Settings, Users). Not for sudo.
            fingerprint.enable = true;
          };

          home-manager.users.${user} = {
            home.stateVersion = "26.11";

            # squeekboard has its style built in and reads no file of its own,
            # but as a GTK 3 app it takes the user's CSS over it.
            xdg.configFile."gtk-3.0/gtk.css".source = ./keyboard.css;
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
            # main every hour: the kernel and GNOME Mobile are on no other.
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

            # The cache's key, and the one nixbuild.net signs this account's
            # builds with. With the second a system built through that
            # builder on rocinante can be copied here over SSH (README,
            # "The phone"), to try what isn't pushed. A trusted key may
            # sign any path, so this trusts both as much as
            # cache.nixos.org.
            trusted-public-keys = [
              "cache.bw20.nl-1:kiW0e/GZf1s0tm3UaPIIcQjrLHU2tDWaVmnPCykTp9U="
              "nixbuild.net/TWTWBN-1:HwKxW0Mo4/xbEvEA/eFlLTEOHsPVYoFJQCLV4vCPe4s="
            ];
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

          # niri as a second session, GNOME staying the default, with Weinig as
          # its shell in the form of a phone: a status bar, which the shade
          # with what is switched and the notifications comes down from, and
          # the line along the bottom. Weinig's niri with it, for its gestures
          # on that line: up is home, up and a pause the overview, along it
          # the app next to this one.
          programs.weinig = {
            enable = true;
            form = "phone";
            launcher.enable = false;
            niri.enable = false;
            system.appLaunch.enable = false;
            system.keyring.enable = false;
            system.terminal.enable = false;
            wallpaper.interval = null;

            # A phone is put down sooner than a laptop is left: locked and
            # dark after a minute, asleep after five. The lock screen has the
            # keys for a PIN, and takes a finger on the reader as well.
            idle = {
              lockAfter = 60;
              screenOffAfter = 60;
              suspendAfter = 300;
            };

            # What a desktop has and this doesn't yet, or has from GNOME: the
            # greeter and the keyring are GDM's, and niri's config is niri.kdl
            # rather than Weinig's.
            login.enable = false;

            # Its patched niri, which has the gestures on the line: without
            # this it is nixpkgs' own, and the line does nothing.
            niri.patches = true;

            # The camera's hole, which the status bar is as tall as.
            phone.cutout = 44;

            # The folder itself, as on the desktops: what is in it is home's
            # wallpaper, as a dot matrix. Only by hand does it change.
            wallpaper.directory = "${config.users.users.${user}.home}/Pictures/Wallpapers";

            # Larger than a desk's 9, in the screen's own pixels: at a phone's
            # scale those dots are too fine to see as dots.
            wallpaper.dotSize = 14;
          };

          # Four hours of tries, where the other hosts get half an hour
          # (comin.nix): a try fails until dapple has built the commit, up
          # to an hour after the push, and longer when a pin moved, and
          # right after the phone wakes, before it reaches the cache.
          services.comin.buildAttemptsLimit = 24;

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

          # The touchscreen's switch (inhibited: no events, powered down)
          # for the people at the phone, the video group, where the kernel
          # gives it to root alone. For screen-toggle.
          services.udev.extraRules = ''
            ACTION=="add", SUBSYSTEM=="input", KERNEL=="input*", ATTR{name}=="Goodix Berlin Capacitive TouchScreen", RUN+="${lib.getExe' pkgs.coreutils "chgrp"} video /sys%p/inhibited", RUN+="${lib.getExe' pkgs.coreutils "chmod"} g+w /sys%p/inhibited"
          '';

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

          # What turns those gestures on: the edge's height, in logical
          # pixels, and the layer of the on-screen keyboard, squeekboard's,
          # which a swipe down on hides (niri.kdl).
          systemd.user.services.niri.environment = {
            WEINIG_TOUCH_EDGE = "16";
            WEINIG_TOUCH_KEYBOARD = "osk";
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
            # the PIN is set on the phone. Not a hash from sops like the
            # other hosts' users.
            initialPassword = "babieca";
          };
        }
      )
    ];
  };
}
