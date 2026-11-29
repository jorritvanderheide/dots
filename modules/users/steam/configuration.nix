{
  # The Steam box's account, which steam-session.nix logs in at boot. No
  # password and no groups: it can't log in any other way, or use sudo.
  flake.nixosModules.steam = {
    users.users.steam.isNormalUser = true;
  };
}
