{
  inputs,
  ...
}:
{
  flake.nixosConfigurations.clavileno = inputs.nixpkgs.lib.nixosSystem {
    modules =
      (with inputs.self.nixosModules; [
        base

        # Desktop
        steam-session

        # System
        bluetooth
        fan-control
        sound
        ssh-server
        wifi-home

        # Hardware
        clavileno-hardware

        # Users
        nixos
        steam
      ])
      ++ [
        {
          my.ssh-server.allowedUsers = [ "nixos" ];
          my.steam-session.user = "steam";
          networking.hostName = "clavileno";
          system.stateVersion = "26.11";

          # A DualShock 3 pairs over USB and never bonds, so bluez refuses
          # its HID connection unless unbonded devices may connect.
          hardware.bluetooth.input.General.ClassicBondedOnly = false;
        }
      ];
  };
}
