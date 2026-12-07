{
  # Temperatures, power and fans every 15 seconds, one CSV a day in
  # /var/log/thermal (persisted, as /var/log is), to tune the fan curves
  # and the undervolt (hardware.nix) from real sessions, and to see what
  # led up to a GPU error. Kept 90 days.
  flake.nixosModules.clavileno-hardware =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      dir = "/var/log/thermal";

      log = pkgs.writeShellApplication {
        name = "thermal-log";

        runtimeInputs = [
          config.hardware.nvidia.package.bin
          config.services.lact.package
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.gnused
        ];

        text = ''
          # A sensor's hwmon folder, by its driver's name: the numbers change
          # between boots.
          hwmon() {
            for h in /sys/class/hwmon/hwmon*; do
              if [[ "$(< "$h/name")" == "$1" ]]; then
                echo "$h"
                return
              fi
            done
          }

          # The value after a label in LACT's stats, empty if it's missing.
          field() {
            sed -n "s/.*$1: \([0-9.]*\).*/\1/p" <<<"$stats" | head -n 1
          }

          header="time,gpu_c,gpu_hotspot_c,vram_c,gpu_w,gpu_mhz,vram_mhz,gpu_mv,gpu_load_pct,gpu_throttling,cpu_c,gpu_fans_rpm,gpu_fans_pwm,cpu_fan_rpm,cpu_fan_pwm"

          while true; do
            # The GPU's fans (fan1) and the CPU cooler (fan2) are on the
            # board's chip (hardware.nix); Tctl is the CPU's.
            fans=$(hwmon nct6798)
            cpu=$(hwmon k10temp)

            stats=$(lact cli stats 2>/dev/null || true)
            load=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null || true)
            throttling=$(sed -n 's/^Throttling: //p' <<<"$stats" | tr ',' ';')

            file="${dir}/$(date +%F).csv"
            [[ -s "$file" ]] || echo "$header" >"$file"

            echo "$(date +%T),$(field 'Temperatures: GPU'),$(field 'GPU Hotspot'),$(field ', VRAM'),$(sed -n 's/^Power Usage: \([0-9.]*\).*/\1/p' <<<"$stats"),$(field 'GPU Clockspeed'),$(field 'VRAM Clockspeed'),$(field 'GPU Voltage'),$load,$throttling,$(( $(< "$cpu/temp1_input") / 1000 )),$(< "$fans/fan1_input"),$(< "$fans/pwm1"),$(< "$fans/fan2_input"),$(< "$fans/pwm2")" >>"$file"

            sleep 15
          done
        '';
      };
    in
    {
      systemd.tmpfiles.rules = [ "e ${dir} - - - 90d" ];

      systemd.services.thermal-log = {
        after = [ "lactd.service" ];
        description = "Log temperatures, power and fans";

        serviceConfig = {
          ExecStart = lib.getExe log;
          LogsDirectory = "thermal";
          Restart = "always";
          RestartSec = "15s";
        };

        # Not multi-user.target: lactd starts after that, so with after
        # lactd, systemd dropped this from boot to break the cycle.
        wantedBy = [ "lactd.service" ];
      };
    };
}
