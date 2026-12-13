{
  inputs,
  ...
}:
{
  # Kimai: hours per customer and project, and the invoices made from them.
  # nixpkgs' module serves it through its own nginx vhost (php-fpm, not a
  # port), so the vhost gets here what my.ingress.proxies would give it.
  flake.nixosModules.kimai =
    {
      config,
      pkgs,
      ...
    }:
    let
      inherit (inputs.self.lib) site;
      domain = "hours.${site.domain}";
      dump = "${config.services.mysqlBackup.location}/${db}.gz";
      db = config.services.kimai.sites.${domain}.database.name;
      stateDir = "/var/lib/kimai/${domain}";

      invoiceDocuments = pkgs.runCommand "kimai-invoice-documents" { } ''
        mkdir $out
        substitute ${pkgs.kimai}/share/php/kimai/templates/invoice/renderer/default.pdf.twig $out/kor.pdf.twig \
          --replace-fail "{% if taxRow['show'] %}" "{% if taxRow['show'] and taxRow['rate'] > 0 %}"
      '';
    in
    {
      config = {
        services.kimai.sites.${domain} = { };

        my.gatus.endpoints.kimai = {
          group = "productivity";
          url = "https://${domain}/en/login";
        };

        # Invoices (var/data) and the app secret, without what Kimai makes
        # again. The database from its nightly dump, loaded into an empty
        # database, so no table a newer Kimai made outlives it.
        my.offsite-backup.entries.kimai = {
          units = [ "phpfpm-kimai-${domain}.service" ];

          exclude = [
            "${stateDir}/cache"
            "${stateDir}/log"
          ];

          paths = [
            config.services.mysqlBackup.location
            stateDir
          ];

          restore = ''
            mysql=${config.services.mysql.package}/bin/mysql
            $mysql --execute "DROP DATABASE IF EXISTS ${db}; CREATE DATABASE ${db};"
            ${pkgs.gzip}/bin/gunzip --stdout ${dump} | $mysql ${db}
          '';
        };

        my.preservation.systemDirectories = [
          {
            directory = "/var/lib/kimai";
            group = config.services.nginx.group;
            mode = "0770";
            user = "kimai";
          }
          {
            directory = config.services.mysqlBackup.location;
            mode = "0700";
            user = config.services.mysqlBackup.user;
          }
        ];

        # Kimai and the dump log in over the socket (unix_socket), so
        # MariaDB needs no port, not even on localhost.
        services.mysql.settings.mysqld.skip-networking = true;

        # Before the offsite backup at 03:00, so it takes this night's.
        services.mysqlBackup = {
          enable = true;
          calendar = "02:30";
          databases = [ db ];
          singleTransaction = true;
        };

        services.nginx.virtualHosts.${domain} = {
          forceSSL = true;
          listenAddresses = [ config.my.ingress.tailnetIp ];
          useACMEHost = site.domain;

          extraConfig = inputs.self.lib.tailnetOnly + ''
            add_header X-Content-Type-Options "nosniff" always;
            add_header X-Frame-Options "SAMEORIGIN" always;
            add_header Referrer-Policy "no-referrer" always;
          '';
        };

        # nixpkgs' scripts fail shellcheck, harmlessly: kimai-init leaves
        # `umask $oldUmask` unquoted, umask's own output; MariaDB's start
        # leaves its Galera variables unquoted so they vanish when empty.
        systemd.services = {
          "kimai-init-${domain}" = {
            enableStrictShellChecks = false;

            # Its cache:clear, for a new design: Twig keeps compiled
            # templates by path, which stays the same.
            restartTriggers = [ invoiceDocuments ];

            # A deploy only restarts active units, and a oneshot that has
            # exited isn't: without this, a new Kimai or local.yaml would
            # run on the old cache and schema until the next boot.
            serviceConfig.RemainAfterExit = true;
          };

          mysql = {
            enableStrictShellChecks = false;

            # On top of nixpkgs' own. Not MemoryDenyWriteExecute: PCRE2's
            # JIT. @chown after the denies: mysql_install_db, in preStart,
            # chowns the data directory to mysql, which it already is. Not
            # PrivateUsers: unix_socket logins go by the client's uid,
            # which every other user's becomes in its namespace.
            serviceConfig =
              inputs.self.lib.sandbox
              // inputs.self.lib.restartAlways
              // {
                PrivateUsers = false;
                SystemCallFilter = inputs.self.lib.sandbox.SystemCallFilter ++ [ "@chown" ];
              };
          };
        };

        # Kimai's own PDF design, without the 0% VAT row a template with no
        # VAT still prints: under the KOR an invoice shows no VAT at all.
        # The template's design "kor". In var/invoices, Kimai's default:
        # its templates load only from under its own directory.
        systemd.tmpfiles.rules = [ "L+ ${stateDir}/invoices - - - - ${invoiceDocuments}" ];
      };
    };
}
