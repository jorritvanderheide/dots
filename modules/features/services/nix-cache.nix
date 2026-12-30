{
  lib,
  ...
}:
{
  # A Nix cache of dapple's store, on the tailnet only, for what takes long
  # to build and cache.nixos.org doesn't have: Weinig's patched niri, which
  # every machine would otherwise compile itself, the VM test's included,
  # and babieca's system, which the phone can't build.
  # dapple builds both from Codeberg, or babieca's from the dots' mirror on
  # GitHub where Codeberg can't be asked, minutes after a push there and every
  # hour besides, Weinig's niri with Weinig's own nixpkgs, as Weinig's CI
  # and VM test do, and keeps them from the garbage collector. Harmonia
  # serves the whole store, signed with a key in sops, so only the tailnet
  # reaches it: anything built here can be fetched by its hash.
  flake.nixosModules.nix-cache =
    {
      config,
      pkgs,
      ...
    }:
    let
      subdomain = "cache";
      port = 5000;
      roots = "/var/lib/nix-cache";

      # What the build tried last, a line of name and revision each, for
      # the watch to compare with: not what it built, or a build that
      # fails would start again every few minutes.
      tried = "${roots}/.tried";

      # The remote that answered and the commit a branch is at there, or
      # no commit when it has no such branch: the first of the remotes
      # given that can be asked, the build's own before its mirrors.
      # Fails when none can.
      revision = ''
        revision() {
          local branch="$1" url out
          shift
          for url in "$@"; do
            if out="$(timeout 60 git ls-remote "$url" "refs/heads/$branch")"; then
              echo "$url ''${out%%[[:space:]]*}"
              return
            fi
            echo "nix-cache: couldn't ask $url for $branch" >&2
          done
          return 1
        }
      '';
    in
    {
      options.my.nix-cache = {
        builds = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                attr = lib.mkOption {
                  type = lib.types.str;
                  description = "The flake output to build.";
                };

                branch = lib.mkOption {
                  type = lib.types.str;
                  default = "main";
                  description = "The branch to build it from.";
                };

                mirrors = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = "Copies of the repository, asked in turn and built from where `url` can't be asked. One that is behind builds an older commit, until `url` answers again.";
                };

                optional = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = "Whether the branch may be missing: then nothing is built and the last build's root goes.";
                };

                url = lib.mkOption {
                  type = lib.types.str;
                  description = "The Git repository of the flake.";
                };
              };
            }
          );
          default = {
            # babieca's system, through the aarch64 builder
            # (aarch64-builder.nix), for the phone's comin to fetch: it
            # builds nothing itself. From main as it is, signed or not;
            # the phone checks the signature before it deploys.
            # With the mirror on GitHub, which Codeberg pushes to, for
            # when Codeberg can't be asked. Not for the trial below: a
            # mirror that is behind would say its branch is gone.
            babieca = {
              attr = "nixosConfigurations.babieca.config.system.build.toplevel";
              mirrors = [ "https://github.com/jorritvanderheide/dots" ];
              url = "https://codeberg.org/BW20/dots";
            };

            # What the phone's comin deploys before main, with `test`
            # (comin.nix): a trial for the phone alone, which the other
            # hosts don't deploy. The branch is only there during one.
            babieca-testing = {
              attr = "nixosConfigurations.babieca.config.system.build.toplevel";
              branch = "testing-babieca";
              optional = true;
              url = "https://codeberg.org/BW20/dots";
            };

            weinig-niri = {
              attr = "packages.x86_64-linux.niri";
              url = "https://codeberg.org/BW20/weinig-shell";
            };
          };
          description = "What dapple builds and keeps for the cache, by a name for its garbage collector root, each a flake output on a branch.";
        };
      };

      config = {
        sops.secrets.harmonia_signing_key = { };

        my.ingress.proxies.${subdomain} = {
          inherit port;

          status = {
            group = "infra";
            name = "Nix cache";
            path = "/nix-cache-info";
          };
        };

        # Across reboots, as / starts empty: else the first build after one
        # only finds what the garbage collector has left.
        my.preservation.systemDirectories = [
          {
            directory = roots;
            mode = "0755";
          }
        ];

        services.harmonia.cache = {
          enable = true;
          signKeyPaths = [ config.sops.secrets.harmonia_signing_key.path ];

          settings = {
            bind = "127.0.0.1:${toString port}";

            # After cache.nixos.org (40), which has the rest.
            priority = 50;
          };
        };

        # Each a root of its own, replaced by the newest, so that the garbage
        # collector keeps the last build and lets the one before go.
        systemd.services.nix-cache-build = {
          after = [ "network-online.target" ];
          description = "Build what the Nix cache keeps";
          serviceConfig.Type = "oneshot";
          wants = [ "network-online.target" ];

          # Logged in to Codeberg, for asking it and for what Nix fetches
          # from it (comin.nix).
          environment = config.my.codeberg.gitEnvironment;

          # ssh for babieca's build: as root Nix doesn't go through its
          # daemon, so it connects to the builder from here.
          path = [
            config.nix.package
            config.programs.ssh.package
            pkgs.git
          ];

          # A run starts as a push comes in, which is when comin deploys:
          # a switch that changed this unit would restart the run and wait
          # for it, hours for the phone's system. The next run has the new
          # unit.
          restartIfChanged = false;

          # The branch's commit is asked for first and that commit built,
          # so that a remote that can't be reached fails the run: Nix
          # would build the commit it fetched last, with only a warning.
          # Every build is tried, and one that failed fails the unit at
          # the end, which the status page tells as units/<host>
          # (unit-health.nix). Next to each root, in <name>.rev, the commit
          # it was built from.
          script = ''
            failed=()
            tried=""

            ${revision}
            build() {
              local name="$1" branch="$2" attr="$3" optional="$4" asked url rev
              shift 4

              if ! asked="$(revision "$branch" "$@")"; then
                tried+="$name ?"$'\n'
                failed+=("$name")
                return
              fi
              url="''${asked%% *}"
              rev="''${asked#* }"
              tried+="$name $rev"$'\n'

              if [[ -z "$rev" ]]; then
                if [[ "$optional" == 1 ]]; then
                  rm -f "${roots}/$name" "${roots}/$name.rev"
                else
                  echo "nix-cache: $url has no $branch" >&2
                  failed+=("$name")
                fi
                return
              fi

              if nix build --out-link "${roots}/$name" "git+$url?ref=refs/heads/$branch&rev=$rev#$attr"; then
                echo "$rev" > "${roots}/$name.rev"
              else
                echo "nix-cache: couldn't build $name from $rev" >&2
                failed+=("$name")
              fi
            }

            ${lib.concatStrings (
              lib.mapAttrsToList (name: build: ''
                build ${
                  lib.escapeShellArgs (
                    [
                      name
                      build.branch
                      build.attr
                      (if build.optional then "1" else "0")
                      build.url
                    ]
                    ++ build.mirrors
                  )
                }
              '') config.my.nix-cache.builds
            )}
            printf '%s' "$tried" > ${tried}

            if ((''${#failed[@]})); then
              echo "nix-cache: failed: ''${failed[*]}" >&2
              exit 1
            fi
          '';
        };

        # Starts the build when a branch is at another commit than the
        # build tried last, so the phone's system is on its way minutes
        # after a push rather than at the next hour. It asks the remote
        # itself: comin's hooks only know main and this host's own testing
        # branch, and run for neither a commit it can't evaluate nor one
        # that isn't signed. Starting a build that runs does nothing, and
        # a push during one is still another commit than the one tried
        # when it ends. A remote that can't be asked counts as the build
        # has it, with a question mark, so that one being away neither
        # starts a build every few minutes nor keeps the others from
        # theirs, and is left to the hourly build to report.
        systemd.services.nix-cache-watch = {
          after = [ "network-online.target" ];
          description = "Start the Nix cache's build when a branch has moved";
          environment = config.my.codeberg.gitEnvironment;
          path = [ pkgs.git ];
          serviceConfig.Type = "oneshot";
          wants = [ "network-online.target" ];

          script = ''
            seen=""

            ${revision}
            ${lib.concatStrings (
              lib.mapAttrsToList (name: build: ''
                asked="$(revision ${
                  lib.escapeShellArgs (
                    [
                      build.branch
                      build.url
                    ]
                    ++ build.mirrors
                  )
                })" || asked="? ?"
                seen+=${lib.escapeShellArg name}" ''${asked#* }"$'\n'
              '') config.my.nix-cache.builds
            )}
            if [[ "$seen" != "$(cat ${tried} 2>/dev/null)"$'\n' ]]; then
              systemctl start --no-block nix-cache-build.service
            fi
          '';
        };

        # The backstop of the watch below, and what tries a failed build
        # again.
        systemd.timers.nix-cache-build = {
          wantedBy = [ "timers.target" ];

          timerConfig = {
            OnCalendar = "hourly";
            Persistent = true;
            RandomizedDelaySec = "5m";
          };
        };

        systemd.timers.nix-cache-watch = {
          timerConfig.OnCalendar = "*:0/5";
          wantedBy = [ "timers.target" ];
        };
      };
    };
}
