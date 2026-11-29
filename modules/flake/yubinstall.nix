{
  inputs,
  ...
}:
{
  yubinstall.authorizedKeys = inputs.self.lib.authorizedKeys;

  # The installer, its rehearsal VM and ISO, as this flake's packages:
  # `nix run .#yubinstall`, `nix run .#yubinstall-vm` and
  # `nix build .#yubinstall-iso` (README, "Installation"). What they read
  # about a host is its yubinstall options, which the base bundle sets.
  imports = [ inputs.yubinstall.flakeModules.default ];

  # From dapple, not yubinstall's default, the first host by name: even
  # that URL evaluates far enough to need the host's hardware report, which
  # a host not yet installed doesn't have, and a new host can sort first
  # (clavileno did). The URL is the base bundle's, the same on every host.
  yubinstall.repository = inputs.self.nixosConfigurations.dapple.config.yubinstall.repository.url;
}
