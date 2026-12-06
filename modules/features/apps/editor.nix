_: {
  flake.nixosModules.editor =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      config = {
        # niri draws the border and rounds the corners. Zed's own border sits inside
        # that, with a different radius, as a second line. Its `window_decorations`
        # setting left that line there on 1.25.3, this doesn't.
        environment.sessionVariables.ZED_WINDOW_DECORATIONS = "server";

        home-manager.sharedModules = [
          {
            home = {
              sessionVariables.EDITOR = "zeditor --wait";

              packages = with pkgs; [
                nixd
                nixfmt
              ];
            };

            programs.zed-editor = {
              enable = true;

              extensions = [
                "jj-lsp"
                "nix"
                "vue"
              ];

              userSettings = {
                auto_update = false;
                base_keymap = "VSCode";
                load_direnv = "shell_hook";
                vim_mode = false;

                # The adapter from nixpkgs rather than Zed's ACP registry: the
                # registry has Zed npm-install it into ~/.local/share/zed, and
                # two installs racing each other there left packages empty.
                agent_servers.claude-acp = {
                  args = [ ];
                  command = lib.getExe pkgs.claude-agent-acp;
                  type = "custom";
                };

                languages.Nix = {
                  format_on_save = "on";

                  language_servers = [
                    "jj-lsp"
                    "nixd"
                  ];
                };

                # nixd can resolve option names/types/docs for anything
                # reachable from the flake's own evaluated option tree, so
                # e.g. `home-manager.users.jorrit.programs.<TAB>` completes
                # and hovers with real docs. It can't see *into* freeform
                # settings blobs like programs.zed-editor.userSettings
                # itself though: those are typed as arbitrary JSON on the
                # home-manager side, so there's no Nix-level schema for
                # Zed's own keys (vim_mode, base_keymap, ...) to complete
                # against.
                lsp.nixd.settings = {
                  formatting.command = [ "nixfmt" ];
                  nixpkgs.expr = ''import (builtins.getFlake "/etc/nixos").inputs.nixpkgs { }'';
                  options.nixos.expr = ''(builtins.getFlake "/etc/nixos").nixosConfigurations.${config.networking.hostName}.options'';
                };

                # A cold start restores the last session even when given a
                # path, so `zeditor /etc/nixos` from the keybind opened the
                # last project too, in a second window. The launchpad lists
                # recent projects instead.
                restore_on_startup = "launchpad";
              };
            };
          }
        ];

        my.preservation.homeDirectories = [
          ".config/zed"
          ".local/share/zed"
        ];

        # Enable nix-ld for the vue extension's language server, which Zed
        # downloads itself as a prebuilt binary rather than getting it from
        # Nix. (The nix extension's LSP, nixd, comes from home.packages and
        # doesn't need this.)
        programs.nix-ld.enable = true;
      };
    };
}
