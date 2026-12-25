{
  inputs,
  ...
}:
{
  flake.nixosModules.core =
    {
      config,
      pkgs,
      ...
    }:
    {
      imports = [
        inputs.self.nixosModules.sops
      ];

      config = {
        services.pcscd.enable = true;
        users.users.root.hashedPasswordFile = config.sops.secrets.user_password_root.path;

        # For editing secrets with a YubiKey (README, "Secrets and keys"):
        # age-plugin-yubikey needs pcscd running and itself on PATH to reach
        # the hardware. No service uses it; the host decrypts with its own
        # age key.
        environment.systemPackages = [ pkgs.age-plugin-yubikey ];

        # With security.polkit.enable on (pulled in by NetworkManager),
        # services.pcscd.package is pcscliteWithPolkit, whose pcscd runs as an
        # unprivileged "pcscd" user and needs its own device permission to
        # open the YubiKey over libusb. Without this it fails with
        # LIBUSB_ERROR_ACCESS before any client gets to authenticate. Clients
        # are then let in by polkit's default policy: an active local
        # session only.
        services.udev.extraRules = ''
          SUBSYSTEM=="usb", ATTR{idVendor}=="1050", GROUP="pcscd", MODE="0660"
        '';

        sops = {
          # The host's own age key, straight on /persist (the installer puts it
          # there). On LUKS, so it's as safe as the disk (the TPM only
          # unlocks under our secure boot); the alternative is a YubiKey
          # needed at every boot, or left plugged in for a thief.
          age.keyFile = "/persist/system/var/lib/sops/age.key";

          # A password hash, like the users' (lib.mkUser).
          secrets.user_password_root.neededForUsers = true;
        };

        # Every password comes from a hashedPasswordFile (root's here, the
        # users' in lib.nix), set again at each activation, so a rotated one
        # applies on deploy. With mutable users, NixOS only sets a password
        # when it creates the user: the next boot (the root wipe rebuilds
        # /etc/shadow).
        users.mutableUsers = false;
      };
    };
}
