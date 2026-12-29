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
        (
          { lib, ... }:
          {
            my.ssh-server.allowedUsers = [ "nixos" ];
            my.steam-session.user = "steam";
            networking.hostName = "clavileno";
            system.stateVersion = "26.11";

            # A DualShock 3 pairs over USB and never bonds, so bluez refuses
            # its HID connection unless unbonded devices may connect.
            hardware.bluetooth.input.General.ClassicBondedOnly = false;

            # comin builds flake-input packages (lanzaboote, sops, comin)
            # here after a flake update, and core's batch policy still
            # takes CPU from a running game. Idle only gets the cores the
            # game leaves free.
            nix.daemonCPUSchedPolicy = lib.mkForce "idle";

            # No snapshots: /persist is the Steam library, which fills most
            # of the disk and rewrites large files with every update, so
            # snapshots of it filled the pool within a month, and a full
            # pool boots into emergency mode. Games download again.
            services.sanoid.enable = lib.mkForce false;
          }
        )
      ];
  };
}
