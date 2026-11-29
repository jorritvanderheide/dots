{
  # The home Wi-Fi networks, apart from the laptop's others (default.nix),
  # for a host that stays home and needs no other network's password. Not
  # tied to a user: a host whose only user logs in at boot, or none, still
  # connects.
  flake.nixosModules.wifi-home =
    { config, lib, ... }:
    let
      # The variable each profile uses, and its sops key.
      secrets = {
        WIFI_HOME_24_SSID = "wireless_home_24_ssid";
        WIFI_HOME_PSK = "wireless_home";
        WIFI_HOME_SSID = "wireless_home_ssid";
      };
    in
    {
      config = {
        sops.secrets = lib.genAttrs (lib.attrValues secrets) (_: { });

        networking.networkmanager.ensureProfiles = {
          environmentFiles = [ config.sops.templates."wireless-home.env".path ];

          profiles = {
            home = {
              ipv4.method = "auto";
              ipv6.method = "auto";

              connection = {
                autoconnect-priority = 10;
                id = "Home";
                type = "wifi";
              };

              wifi = {
                mode = "infrastructure";
                ssid = "$WIFI_HOME_SSID";
              };

              wifi-security = {
                key-mgmt = "wpa-psk";
                psk = "$WIFI_HOME_PSK";
              };
            };

            home-24 = {
              ipv4.method = "auto";
              ipv6.method = "auto";

              connection = {
                id = "Home 2.4";
                type = "wifi";
              };

              wifi = {
                mode = "infrastructure";
                ssid = "$WIFI_HOME_24_SSID";
              };

              wifi-security = {
                key-mgmt = "wpa-psk";
                psk = "$WIFI_HOME_PSK";
              };
            };
          };
        };

        # The env file NM's own ensure-profiles unit reads.
        sops.templates."wireless-home.env" = {
          restartUnits = [ "NetworkManager-ensure-profiles.service" ];

          content = lib.concatStrings (
            lib.mapAttrsToList (var: key: "${var}=${config.sops.placeholder.${key}}\n") secrets
          );
        };
      };
    };
}
