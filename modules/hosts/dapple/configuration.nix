{
  inputs,
  ...
}:
{
  flake.nixosConfigurations.dapple = inputs.nixpkgs.lib.nixosSystem {
    modules =
      (with inputs.self.nixosModules; [
        base

        # System
        media-library
        aarch64-builder
        ssh-server

        # Services
        blog
        blog-jeltje
        calibre-web
        contacts
        filebrowser
        flake-archive
        forgejo-runner
        gatus
        headscale
        home-assistant
        immich
        ingress
        jellyfin
        kimai
        nix-cache
        new-leaf
        ntfy
        pubhubs-preview
        servarr
        stw-demo
        syncthing
        vault
        vaultwarden
        voice-memos

        # Users
        nixos
      ])
      ++ [
        (
          {
            config,
            lib,
            ...
          }:
          {
            hardware.facter.detected.dhcp.interfaces = [ config.my.lan.interface ];
            my.calibre-web.lanSync.enable = true;
            my.forgejo-runner.connections.bw20 = "e0bbfda6-5c10-4cc0-b7b7-e00b8c951e7d";
            my.forgejo-runner.connections.ict-netwerk-nijmegen = "867084d1-c8ac-4a70-b8d2-80034f5d49ef";
            my.lan.interface = "enp2s0";
            my.offsite-backup.enable = true;
            my.ssh-server.allowedUsers = [ "nixos" ];
            my.ssh-server.lanAccess.enable = true;
            my.tailscale.advertiseRoutes = [ config.my.lan.subnet ];
            networking.hostName = "dapple";
            system.stateVersion = "26.05";

            # dapple is wired-only, and rtw89 can't bring the Realtek card's
            # WiFi back up once a switch restarts NetworkManager ("mac init
            # fail, ret:-110"), which fails the deploy.
            boot.blacklistedKernelModules = [ "rtw89_8852be" ];

            # nixos-facter finds the Realtek card's Bluetooth, which nothing
            # here uses.
            hardware.facter.detected.bluetooth.enable = false;

            my.media-library = {
              groupUsers = [ "nixos" ];

              # Dedicated SSD for the media library (zmedia pool).
              disk = "/dev/disk/by-id/ata-Samsung_SSD_850_EVO_500GB_S3R3NF1JA78029H";
            };

            my.new-leaf.users = [
              "jeltje"
              "jorrit"
            ];

            my.servarr = {
              recyclarr.enable = true;
              soulseek.enable = true;
              webuiUser = "jorrit";
            };

            # A NetworkManager default, for a modem dapple doesn't have.
            networking.modemmanager.enable = false;

            # With iptables, tailscaled's own INPUT rules accept everything
            # from tailscale0 before NixOS's get to drop it, so the ports
            # ingress, ssh-server and syncthing open on tailscale0 would only
            # be decoration. In nftables, a drop in NixOS's table holds
            # whatever tailscaled's table accepts.
            networking.nftables.enable = true;

            # The jump host to Rootnet, which only lets the home IP in
            # (rootnet in jorrit's ssh.nix). After ssh-server.nix's global
            # AllowTcpForwarding no, as a Match block runs to the end.
            services.openssh.extraConfig = lib.mkAfter ''
              Match User nixos
                AllowTcpForwarding yes
                PermitOpen 185.173.20.56:22
            '';

            # preservation.nix pins this to 3000 for the installer's benefit
            # on a fresh install (chowning /etc/nixos before the name resolves
            # on the live ISO). dapple already exists with this group at 997;
            # keep that, or every already-persisted file/dir owned by group
            # nixos silently orphans from the name on switch.
            users.groups.nixos.gid = lib.mkForce 997;
          }
        )
      ];
  };
}
