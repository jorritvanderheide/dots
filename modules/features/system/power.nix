{
  flake.nixosModules.power =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.my.power;

      cpuVendor =
        let
          facterCpu = config.hardware.facter.report.hardware.cpu or null;
          vendorName =
            if facterCpu != null && facterCpu != [ ] then
              (builtins.head facterCpu).vendor_name or null
            else
              null;
        in
        if vendorName == "GenuineIntel" then
          "intel"
        else if vendorName == "AuthenticAMD" then
          "amd"
        else
          null;

      # Detect whether any device in a facter hardware category uses a given
      # kernel driver, so modprobe tunables only emit for matching hardware.
      hasDriver =
        category: driver:
        let
          devices = config.hardware.facter.report.hardware.${category} or [ ];
        in
        builtins.any (d: (d.driver_module or null) == driver) devices;
    in
    {
      options.my.power = {
        laptop.enable = lib.mkEnableOption "laptop-specific power optimizations";
      };

      config = lib.mkMerge [
        {
          powerManagement = {
            enable = true;

            # intel_pstate=active and amd_pstate=active only offer
            # performance and powersave; the others need acpi-cpufreq.
            cpuFreqGovernor = lib.mkDefault "powersave";
          };
        }

        (lib.mkIf cfg.laptop.enable {
          boot.extraModprobeConfig = lib.concatStringsSep "\n" (
            lib.optionals (hasDriver "network_controller" "iwlwifi") [
              "options iwlwifi power_save=1"
              "options iwlmvm power_scheme=3"
            ]
            ++ lib.optionals (hasDriver "sound" "snd_hda_intel") [
              "options snd_hda_intel power_save=1 power_save_controller=Y"
            ]
          );

          services = {
            upower.enable = true;

            system76-scheduler = {
              enable = true;
              settings.cfsProfiles.enable = true;
            };

            # thermald only handles Intel CPUs.
            thermald.enable = cpuVendor == "intel";

            # Its power-profiles-daemon API is what the shell's power
            # profile switch uses. On battery, balanced becomes TuneD's
            # balanced-battery by itself (ppdSettings.battery).
            tuned.enable = true;
          };
        })

        (lib.mkIf (cpuVendor == "amd") {
          boot.kernelParams = [ "amd_pstate=active" ];
        })

        (lib.mkIf (cpuVendor == "intel") {
          boot.kernelParams = [ "intel_pstate=active" ];
        })
      ];
    };
}
