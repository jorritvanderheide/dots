{
  inputs,
  lib,
  ...
}:
{
  flake.nixosModules.core =
    {
      config,
      ...
    }:
    let
      report = inputs.self + "/modules/hosts/${config.networking.hostName}/facter.json";
      hasReport = builtins.pathExists report;
    in
    {
      # A new host has none until the installer gathers it, and the
      # installer reads the host's yubinstall settings before that.
      hardware.facter.reportPath = lib.mkIf hasReport report;

      # What the report gives otherwise. Every host with the core is x86_64
      # (systems.nix).
      nixpkgs.hostPlatform = lib.mkIf (!hasReport) "x86_64-linux";
    };
}
