{
  inputs,
  ...
}:
{
  # The Fairphone 5, without the base bundle: its core is ZFS on LUKS
  # behind secure boot and a TPM, and the phone has no TPM, boots through
  # U-Boot and keeps one ext4 root on its userdata partition
  # (nixos-fairphone-fp5's hardware module). So no sops, comin or
  # preservation yet either, as the features that use them count on that
  # core.
  flake.nixosConfigurations.babieca = inputs.nixpkgs-babieca.lib.nixosSystem {
    modules = [
      inputs.nixos-fairphone-fp5.nixosModules.gnome-mobile
      inputs.self.nixosModules.locale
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
          hardware.fairphone5.enable = true;
          networking.hostName = "babieca";
          system.stateVersion = "26.11";

          # For a rebuild on the phone: Nix runs git to fetch this flake and
          # its git inputs.
          environment.systemPackages = [ pkgs.git ];

          # sshd's port, on the tailnet only (services.openssh, below).
          networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 22 ];

          nix.settings = {
            experimental-features = [
              "nix-command"
              "flakes"
            ];

            # The key nixbuild.net signs this account's builds with. With it
            # a system built through that builder elsewhere can be copied
            # here over SSH (README, "The phone"), so the phone doesn't
            # compile its kernel or GNOME Mobile itself. A trusted key may
            # sign any path, so this trusts that account as much as
            # cache.nixos.org.
            trusted-public-keys = [
              "nixbuild.net/TWTWBN-1:HwKxW0Mo4/xbEvEA/eFlLTEOHsPVYoFJQCLV4vCPe4s="
            ];
          };

          nixpkgs.config = {
            # The hardware module turns on every firmware, which is unfree.
            allowUnfree = true;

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
