{
  inputs,
  ...
}:
{
  # Home Manager as a NixOS module, with the system's pkgs. Its own name, as
  # babieca takes it without the core (bundles/base.nix).
  flake.nixosModules.home-manager = {
    home-manager = {
      backupFileExtension = "backup";
      extraSpecialArgs = { inherit inputs; };
      useGlobalPkgs = true;
      useUserPackages = true;
    };

    imports = [
      inputs.home-manager.nixosModules.home-manager
    ];
  };
}
