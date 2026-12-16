{
  # A demo of Sphere Transgression Watch's redesign, at stw.<domain>, public so
  # the research team can see it before it reaches the live site. Temporary:
  # drop this once the redesign is merged and on GitLab Pages.
  #
  # Copied over by hand, like the PubHubs preview, so a new version of the
  # branch needs no deploy here. In a checkout of deploy11's
  # feature/dark-redesign branch:
  #
  #   nix build
  #   rsync -rc --delete --chmod=D755,F644 result/ dapple:/var/lib/stw-demo/
  #
  # -c, as every file in the Nix store has the same time: by size and time
  # alone, rsync would skip a changed file of the same size.
  flake.nixosModules.stw-demo =
    {
      config,
      ...
    }:
    let
      inherit (config.my.ingress.public.stw) domain;
      dir = "/var/lib/stw-demo";
    in
    {
      config = {
        # A subdomain, so the wildcard certificate covers it; its A record in
        # deSEC points at the router, as pubhubs's does.
        my.ingress.public.stw.status = {
          group = "productivity";
          name = "stw-demo";
          path = "/";
        };

        # A copy of a build, so it needs no offsite backup. The nixos user owns
        # it, as that's who rsyncs over SSH.
        my.preservation.systemDirectories = [
          {
            directory = dir;
            group = "users";
            mode = "0755";
            user = "nixos";
          }
        ];

        services.nginx.virtualHosts.${domain} = {
          root = dir;

          # The live site is www.sphere-transgression-watch.org; the demo
          # shouldn't show up in search results next to it. robots.txt has to
          # keep allowing crawlers, or they never see this header.
          extraConfig = ''
            add_header X-Content-Type-Options "nosniff" always;
            add_header X-Robots-Tag "noindex" always;
          '';

          # A single-page app: its routes (/sphere/health, /about) are
          # index.html, which the browser routes. GitLab Pages does this with
          # 404.html, a copy, but with a 404 status.
          locations."/".tryFiles = "$uri $uri/ /index.html";
        };
      };
    };
}
