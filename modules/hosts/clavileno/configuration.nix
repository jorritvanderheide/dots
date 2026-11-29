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
        }
      ];
  };
}
