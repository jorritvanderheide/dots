{
  inputs,
  ...
}:
{
  # Deploys what's pushed to Codeberg: comin polls the repository, builds
  # this host's configuration from the newest commit on main signed by a
  # key in lib.commitSigners, and switches to it. A testing-<host> branch
  # on top of main goes first, with `test`, which a reboot undoes. The
  # signature is what takes a YubiKey: commits are signed as they are
  # pushed, with the PIV key on one (git.nix).
  flake.nixosModules.comin =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.my.comin;

      # Whether this host has a token for Codeberg in its secrets, by the
      # name alone, which a sops file has in the clear: the hosts get it
      # one at a time.
      hasToken = lib.hasInfix "\ncodeberg_token:" (
        "\n" + builtins.readFile (inputs.self + "/secrets/${config.networking.hostName}.yaml")
      );
      url = "${inputs.self.lib.site.statusPage}/api/v1/endpoints/deploys_${config.networking.hostName}/external";

      # On a desktop, also a notification in the person's session, through
      # their systemd user manager: comin's own desktop client would need
      # its control socket, which is root's alone (grpc.unix_socket_mode).
      # Skipped when nobody is logged in.
      notify = lib.optionalString config.services.graphical-desktop.enable ''
        commit="''${COMIN_GIT_SHA:0:12}: ''${COMIN_GIT_MSG%%$'\n'*}"
        if [[ -n "$COMIN_ERROR_MSG" || "$COMIN_STATUS" == failed ]]; then
          urgency=critical title="Deploy: $COMIN_PHASE failed" body="$commit"$'\n'"''${COMIN_ERROR_MSG:0:300}"
        elif [[ "$COMIN_PHASE" == deploy ]]; then
          urgency=normal title="Deployed" body="$commit"
        fi
        if [[ -v title ]]; then
          systemd-run --machine=${inputs.self.lib.site.user}@.host --user --quiet --collect \
            ${lib.getExe' pkgs.libnotify "notify-send"} --app-name=comin --icon=system-software-update --urgency="$urgency" "$title" "$body" || true
        fi
      '';

      # Where a failed build is routine (my.comin.reportRetries), only the
      # last try's failure is told. comin doesn't say which try it is, so
      # this counts them, next to comin's own state. Per generation, as
      # comin does, not per commit: a restart makes a new generation of
      # the same commit and comin starts at its first try again, where a
      # count per commit went on and told every try past the limit.
      quiet = lib.optionalString (!cfg.reportRetries) ''
        if [[ "$COMIN_PHASE" == build && ( -n "$COMIN_ERROR_MSG" || "$COMIN_STATUS" == failed ) ]]; then
          tries=0
          if read -r generation count < /var/lib/comin/report-tries && [[ "$generation" == "$COMIN_GENERATION" ]]; then
            tries="$count"
          fi 2>/dev/null
          tries=$((tries + 1))
          echo "$COMIN_GENERATION $tries" > /var/lib/comin/report-tries
          if ((tries < ${toString config.services.comin.buildAttemptsLimit})); then
            exit 0
          fi
        fi
      '';

      # Run after each build and each deployment: a failure of either, or a
      # deployment that worked, goes to the status page (gatus.nix) as
      # deploys/<host>, and in the notification. A build that worked is told
      # by the deployment after it. An evaluation that fails runs neither;
      # `sudo comin status` shows it.
      report = pkgs.writeShellApplication {
        name = "comin-report";

        runtimeInputs = [
          pkgs.curl
          pkgs.systemd
        ];

        # The header on stdin, not in curl's arguments, which any local
        # user can read.
        text = ''
          ${quiet}
          ${notify}
          if [[ -n "$COMIN_ERROR_MSG" || "$COMIN_STATUS" == failed ]]; then
            query=(--data-urlencode success=false --data-urlencode "error=$COMIN_PHASE of ''${COMIN_GIT_SHA:0:12} failed: ''${COMIN_ERROR_MSG:0:300}")
          elif [[ "$COMIN_PHASE" == deploy ]]; then
            query=(--data-urlencode success=true)
          else
            exit 0
          fi

          TOKEN="$(<${config.sops.secrets.gatus_push_token.path})"
          curl -X POST -G -fsS -o /dev/null --retry 3 --retry-all-errors --retry-delay 10 --config - ${lib.escapeShellArg url} "''${query[@]}" <<<"header = \"Authorization: Bearer $TOKEN\""
        '';
      };

      # comin keeps what it switches to in a profile of its own,
      # system-profiles/comin, but Lanzaboote makes boot entries from the
      # system profile alone, so a reboot went back to the last
      # nixos-rebuild. A deployment from main goes in the system profile
      # too, and so in the boot menu. Not testing-<host>'s, which a reboot
      # is meant to undo. If that fails, the report says so. Not where
      # systemd-boot is the loader (babieca): it lists comin's profile
      # itself, and a second profile would be every system twice in its
      # menu.
      deployed = pkgs.writeShellApplication {
        name = "comin-deployed";
        runtimeInputs = [ config.nix.package ];

        text = ''
          if [[ "$COMIN_STATUS" == "done" && "$COMIN_GIT_REF" == */main ]]; then
            new="$(readlink -f /nix/var/nix/profiles/system-profiles/comin)"
            if [[ "$new" != "$(readlink -f /nix/var/nix/profiles/system)" ]]; then
              if ! out="$(nix-env --profile /nix/var/nix/profiles/system --set "$new" 2>&1 &&
                "$new/bin/switch-to-configuration" boot 2>&1)"; then
                export COMIN_ERROR_MSG="no boot entry: ''${out: -300}"
              fi
            fi
          fi
          exec ${lib.getExe report}
        '';
      };
    in
    {
      imports = [ inputs.comin.nixosModules.comin ];

      options.my.codeberg.gitEnvironment = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        readOnly = true;
        description = ''
          What a unit's environment needs for its git, Nix's too, to log
          in to Codeberg, which serves those who do from a backend that
          answers: nothing on a host without the token.
        '';
      };

      options.my.comin.reportRetries = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Whether each failed build try goes to the status page and the
          session, or only the last one, when comin gives up on the
          commit. Off where a try fails as a matter of course: babieca,
          which waits for dapple to build its system.
        '';
      };

      config = {
        sops.secrets.codeberg_token = lib.mkIf hasToken { };
        sops.secrets.gatus_push_token = { };

        # For the deploy by hand in the README, when comin can't: Nix runs
        # git to fetch a git+https flake, and comin's is on its own PATH alone.
        environment.systemPackages = [ pkgs.git ];

        # Git only logs in where it is asked to, which a public repository
        # never does, so it is told to send the token with the first
        # request (proactiveAuth), from a file that only root reads. To
        # Codeberg alone, and only in the units that have this.
        my.codeberg.gitEnvironment = lib.optionalAttrs hasToken {
          GIT_CONFIG_COUNT = "2";
          GIT_CONFIG_KEY_0 = "credential.https://codeberg.org.helper";
          GIT_CONFIG_KEY_1 = "http.https://codeberg.org/.proactiveAuth";
          GIT_CONFIG_VALUE_0 = "store --file=${config.sops.templates.codeberg-git-credentials.path}";
          GIT_CONFIG_VALUE_1 = "basic";
        };

        # Its clone, and the main it saw last, which a newer main has to be
        # on top of. After a force push to main it deploys nothing until
        # this is emptied, which also forgets that.
        my.preservation.systemDirectories = [
          {
            directory = "/var/lib/comin";
            mode = "0700";
          }
        ];

        services.comin = {
          enable = true;
          buildRetryTimer = 600;
          postBuildCommand = lib.getExe report;
          sshAllowedSignersPath = "${pkgs.writeText "comin-allowed-signers" (
            lib.concatLines inputs.self.lib.commitSigners
          )}";

          # Three tries, ten minutes apart: time for a network problem to
          # pass, while a broken build doesn't rebuild and alert forever.
          buildAttemptsLimit = lib.mkDefault 3;

          # Its Prometheus metrics, which nothing here scrapes.
          exporter.listen_address = "127.0.0.1";

          # Through its control socket a local user, a CI job too, could
          # suspend it for good. Its default is the group users.
          grpc = {
            unix_socket_group = "root";
            unix_socket_mode = "0700";
          };

          # A commit that comes in while the one before it still builds is
          # never deployed: its generation is garbage collected before its
          # evaluation starts, and comin sits idle until restarted
          # (nlewo/comin#224). The patch is the fix's PR, #236; drop it once
          # that is in our lock.
          package = inputs.comin.packages.${pkgs.stdenv.hostPlatform.system}.comin.overrideAttrs (old: {
            patches = (old.patches or [ ]) ++ [ ./comin-generation-gc.patch ];
          });

          postDeploymentCommand = lib.getExe (
            if config.boot.loader.systemd-boot.enable then report else deployed
          );

          remotes = [
            (
              {
                name = "codeberg";
                url = "https://codeberg.org/BW20/dots.git";
              }
              // lib.optionalAttrs hasToken {
                auth.access_token_path = config.sops.secrets.codeberg_token.path;
              }
            )
          ];
        };

        # As git's credential store has them. Any name goes with a token.
        sops.templates.codeberg-git-credentials = lib.mkIf hasToken {
          content = ''
            https://git:${config.sops.placeholder.codeberg_token}@codeberg.org
          '';
        };

        # For the inputs its evaluation fetches, which is Nix's git.
        systemd.services.comin.environment = config.my.codeberg.gitEnvironment;
      };
    };
}
