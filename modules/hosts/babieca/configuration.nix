{
  inputs,
  ...
}:
{
  # The Fairphone 5, without the base bundle: its core is ZFS on LUKS
  # behind secure boot and a TPM, and the phone has no TPM, boots through
  # U-Boot and keeps one ext4 root on its userdata partition
  # (nixos-fairphone-fp5's hardware module). It takes what doesn't count
  # on that core: Home Manager, the Nix settings and the shell. No sops,
  # so no comin or the features that read a secret, until its root is
  # encrypted.
  flake.nixosConfigurations.babieca = inputs.nixpkgs-babieca.lib.nixosSystem {
    modules = [
      inputs.nixos-fairphone-fp5.nixosModules.gnome-mobile
    ]
    ++ (with inputs.self.nixosModules; [
      home-manager
      nix-settings

      # The features' lists of what to keep across reboots, which nothing
      # reads here: the root isn't wiped.
      preservation-options

      # System
      locale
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
          home-manager.users.${user}.home.stateVersion = "26.11";
          networking.hostName = "babieca";
          system.stateVersion = "26.11";

          # The root is in LUKS, a phone being what gets lost: the image's
          # root partition is encrypted before it is flashed (README, "The
          # phone"), with a passphrase typed at each boot on unl0kr, an
          # on-screen keyboard. The filesystem inside keeps its label, so
          # the hardware module still finds the root.
          boot.initrd = {
            luks.devices.root.device = "/dev/disk/by-partlabel/nixos";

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

          # For a rebuild on the phone: Nix runs git to fetch this flake and
          # its git inputs.
          environment.systemPackages = [ pkgs.git ];

          hardware.fairphone5 = {
            enable = true;

            # The reader in the power button, for GNOME's lock screen once a
            # finger is enrolled (Settings, Users). Not for sudo.
            fingerprint.enable = true;
          };

          # sshd's port, on the tailnet only (services.openssh, below).
          networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 22 ];

          # The key nixbuild.net signs this account's builds with. With it
          # a system built through that builder elsewhere can be copied
          # here over SSH (README, "The phone"), so the phone doesn't
          # compile its kernel or GNOME Mobile itself. A trusted key may
          # sign any path, so this trusts that account as much as
          # cache.nixos.org.
          nix.settings.trusted-public-keys = [
            "nixbuild.net/TWTWBN-1:HwKxW0Mo4/xbEvEA/eFlLTEOHsPVYoFJQCLV4vCPe4s="
          ];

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

          # The disk's passphrase at boot is the login: whoever typed it gets
          # the session, and the lock screen takes over from there.
          services.displayManager.autoLogin = {
            inherit user;
            enable = true;
          };

          # For the keys the other hosts take, and only from the tailnet (the
          # firewall, above). Not the ssh-server feature, whose host key is a
          # sops secret: sshd makes one here on its first start, and the root
          # keeps it.
          services.openssh = {
            enable = true;
            authorizedKeysInHomedir = false;
            openFirewall = false;

            settings = {
              AllowUsers = [ user ];
              KbdInteractiveAuthentication = false;
              PasswordAuthentication = false;
              PermitRootLogin = "no";
            };
          };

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

          # What gets flashed to the boot slot, next to the disk image in
          # system.build.image (README, "The phone").
          system.build.ubootImage = inputs.nixos-fairphone-fp5.lib.mkUbootImage pkgs;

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
            # are mutable here, so a rebuild leaves the new one alone. Not a
            # hash from sops like the other hosts' users, as the phone has
            # no sops key.
            initialPassword = "babieca";
          };
        }
      )
    ];
  };
}
