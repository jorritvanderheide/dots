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
          wantedBy = [ "multi-user.target" ];

          # On every interface, which the firewall narrows to the tailnet.
          # Not the tailnet address itself, which tailscaled may not have
          # set up yet when this starts. Here, as its first start writes
          # localhost to its config file, which these take precedence over.
          environment = {
            CC_HOST_IP4 = "0.0.0.0";
            CC_HOST_IP6 = "::";
            CC_PORT = toString port;
          };
        };
      };
    };
}
