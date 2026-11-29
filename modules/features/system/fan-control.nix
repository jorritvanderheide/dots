{
  # Fan curves, from any temperature to any fan the kernel can drive: the
  # CoolerControl daemon, run in a browser from the tailnet
  # (http://<host>:11987), for a host with no desktop. Not nixpkgs'
  # programs.coolercontrol, which adds its desktop app.
  flake.nixosModules.fan-control =
    { pkgs, ... }:
    let
      port = 11987;
    in
    {
      # Its settings, curves and UI password, and its data.
      my.preservation.systemDirectories = [
        {
          directory = "/etc/coolercontrol";
          mode = "0700";
        }
        {
          directory = "/var/lib/coolercontrol";
          mode = "0700";
        }
      ];

      # It listens on every interface; only the tailnet reaches it. Its own
      # login guards the UI as well.
      networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ port ];

      systemd = {
        packages = [ pkgs.coolercontrol.coolercontrold ];

        services.coolercontrold = {
          environment.CC_PORT = toString port;
          wantedBy = [ "multi-user.target" ];
        };
      };
    };
}
