{
  inputs,
  lib,
  ...
}:
{
  # The options features list what to keep across reboots in, apart from
  # what acts on them (core/preservation.nix): babieca, whose root isn't
  # wiped, takes the features with these alone, and nothing reads them.
  flake.nixosModules.preservation-options = {
    imports = [
      inputs.preservation.nixosModules.preservation

      # A short name for the system's list in preservation's own option,
      # which takes a path or an attrset ({ directory; user; mode; ... }).
      (lib.mkAliasOptionModule
        [ "my" "preservation" "systemDirectories" ]
        [ "preservation" "preserveAt" "/persist/system" "directories" ]
      )
    ];

    # Every normal user gets these, under their home.
    options.my.preservation = {
      homeDirectories = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Additional home directories to persist across reboots";
      };

      homeFiles = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Additional home files to persist across reboots";
      };
    };
  };
}
