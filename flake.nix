{
  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);

  inputs = {
    import-tree.url = "github:vic/import-tree";
    preservation.url = "github:nix-community/preservation";

    # A commit, so nupdate doesn't move it: comin runs as root and picks
    # what gets deployed, so a newer one is a choice. Past v0.14.0, for
    # postBuildCommand and buildAttemptsLimit (comin.nix). Its
    # flake-compat only serves its default.nix; an input that follows ""
    # isn't fetched.
    comin = {
      url = "github:nlewo/comin/004a55ced41d72340373ebc6774e29a417512638";

      inputs = {
        flake-compat.follows = "";
        nixpkgs.follows = "nixpkgs";
        treefmt-nix.follows = "treefmt-nix";
      };
    };

    disko = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:nix-community/disko";
    };

    flake-parts = {
      inputs.nixpkgs-lib.follows = "nixpkgs";
      url = "github:hercules-ci/flake-parts";
    };

    home-manager = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:nix-community/home-manager/release-26.11";
    };

    # pre-commit only serves its checks.
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";

      inputs = {
        nixpkgs.follows = "nixpkgs";
        pre-commit.follows = "";
      };
    };

    new-leaf = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "git+https://codeberg.org/BW20/new-leaf";
    };

    # Programs built with their config, instead of a file in $HOME through
    # home-manager (terminal.nix).
    nix-wrapper-modules = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:nix-community/nix-wrapper-modules";
    };

    # babieca's kernel, firmware, boot chain and GNOME Mobile. A commit, so
    # nupdate doesn't move it: nothing caches its kernel and GNOME, so each
    # move is hours of building on an aarch64 builder. Its nixpkgs only
    # builds its example images.
    nixos-fairphone-fp5 = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:gian-reto/nixos-fairphone-fp5/5ee4d021bf2e3943e373f7d931411e939432565b";
    };

    # babieca's nixpkgs, apart from the other hosts': a commit, so nupdate
    # doesn't move it. Its kernel and GNOME Mobile are on no cache, so a
    # move can mean an hour or more on an aarch64 builder. Moved by hand, to
    # a commit of nixpkgs' release, which is also when the phone gets its
    # security fixes.
    nixpkgs-babieca.url = "github:nixos/nixpkgs/1fbe61b5b2777efca71359c92e61e1a638760997";

    # Temporary: today's zotero builds on a prebuilt Firefox ESR 140 that
    # nixpkgs marks insecure, and this rev's on an older one from source that
    # isn't marked. permittedInsecurePackages would work too, but Hydra
    # doesn't build insecure packages, so Zotero would build from source
    # here on most nixpkgs updates. Drop when Zotero moves to a newer ESR.
    nixpkgs-zotero.url = "github:nixos/nixpkgs/4975466d324710c576dc11ad614684e6bd8cad8e";

    # A release, moved to the next one by hand once its branch exists, with
    # home-manager's of the same name. Never an older one: services migrate
    # their databases on start, and an older version may not read them.
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";

    # Only its module: dapple builds each site itself, from the site's
    # repository and with the nixpkgs that repository's lock pins
    # (blog.nix, blog-jeltje.nix).
    small-press = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "git+https://codeberg.org/BW20/small-press";
    };

    # The offsite backup's snapshot, entries and restore command
    # (offsite-backup.nix). A release, upgraded by hand: it runs as root,
    # and flake.lock keeps the tag's commit, so a moved tag changes nothing.
    snapback = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "git+https://codeberg.org/BW20/snapback?ref=refs/tags/0.1.0";
    };

    sops-nix = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:Mic92/sops-nix";
    };

    treefmt-nix = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:numtide/treefmt-nix";
    };

    weinig-shell = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "git+https://codeberg.org/BW20/weinig-shell";
    };

    # The installer, its rehearsal VM and ISO, and the hosts' yubinstall options
    # (modules/flake/yubinstall.nix). A release, upgraded by hand: it runs as
    # root and wipes disks, and flake.lock keeps the tag's commit, so a moved
    # tag changes nothing. Its disko is only for its own check.
    yubinstall = {
      url = "git+https://codeberg.org/BW20/nixos-yubinstall?ref=refs/tags/0.1.0";

      inputs = {
        disko.follows = "disko";
        nixpkgs.follows = "nixpkgs";
      };
    };

    # Zotero's MCP server for Claude Code (zotero.nix). On its own nixpkgs:
    # ours marks fastmcp broken against mcp 2.
    zotero-mcp.url = "github:54yyyu/zotero-mcp";
  };
}
