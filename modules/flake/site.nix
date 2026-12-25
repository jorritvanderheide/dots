_: {
  # Facts and keys more than one feature or host needs, in inputs.self.lib
  # with the helpers of lib.nix.
  flake.lib = {
    # Keys that may SSH into the hosts (the nixos user) and the installer ISO.
    authorizedKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFzx+hZiOpD1jBicAGvWOnUWz8MvL3MANPlidpQixGX8 jorrit@rocinante"
    ];

    # Whose signed commits on Codeberg's main the hosts deploy (comin.nix),
    # as lines of an allowed signers file: the PIV key in slot 9a of a
    # YubiKey, which jj signs this flake's commits with on push (git.nix).
    commitSigners = [
      "jorrit+git@bw20.nl ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBBgnjDkyrWlR18eZQB2Hz2ib1cL206CDcQVyF14okyxI9az6plTb36bylehxgLwyXEOTzhCfO7IKG8JdDKB+Ifw= commit signing, YubiKey 29635974"
      "jorrit+git@bw20.nl ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBBO3EPGJ3J+Eo1p6/oYMMeLVeXc6G5WW3nuWCMQugJrdTkKW4F9uVcS1gXcOvBOWHTe2BzBs/FdEO98BzIq9QlM= commit signing, YubiKey 38555351"
    ];

    # Facts more than one host needs.
    site = {
      acmeEmail = "jorrit+acme@bw20.nl";
      domain = "bw20.nl";
      lan.subnet = "192.168.1.0/24";
      vpnDomain = "vpn.bw20.nl";

      # Every host, by name: what the others need to reach it. Headscale
      # hands out tailnet addresses in order, and dapple joined first
      # (README, "A new host").
      hosts = {
        rocinante.tailnetIp = "100.64.0.2";

        babieca = {
          # The phone sleeps and has no backup: of what the hosts report
          # to the status page, only its deploys (gatus.nix).
          deploysOnly = true;

          # Its SSH host key, which the ssh feature pins. The private half
          # is ssh_host_key in secrets/babieca.yaml (ssh-server.nix).
          hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB0Wm8P+gawtqadA3vcCjeq1Q+jwiEHiC8SX5umbRBST";
        };

        clavileno = {
          tailnetIp = "100.64.0.8";

          # Its SSH host key, which the ssh feature pins. The private half
          # is ssh_host_key in secrets/clavileno.yaml (ssh-server.nix).
          hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBeImGFfOLvfxEdmq5gYHWiN/thwX6FPsTzUgTRhELPo";
        };

        dapple = {
          lanIp = "192.168.1.162";
          tailnetIp = "100.64.0.1";

          # Its SSH host key, which the ssh feature pins. The private half
          # is ssh_host_key in secrets/dapple.yaml (ssh-server.nix).
          hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBUeoBcfcYFUgUVYghcX5iksqBYrwIB/fgB/6QTucQ0L";
        };
      };

      # Gatus, on dapple (gatus.nix): what every host reports its disks to.
      statusPage = "https://status.bw20.nl";

      # rocinante's documents and vault and dapple's copy (file-sync.nix,
      # syncthing.nix), and the phone's voice memos. A device's ID is the
      # hash of its key: rocinante's is in sops, dapple's in its persisted
      # state, the phone's in Syncthing-Fork.
      syncthing = {
        port = 22000;

        devices = {
          dapple = "T5ZF3AC-HREZOUC-4MKGOWC-3PEWHOZ-WT75JQF-UTKPCZ6-2TN4TKZ-OWUXZQE";
          phone = "YN3ZHQN-YJ75CV4-EDE6J53-R2M3FFX-TW6VDTT-YGQFL2N-7EX37VE-6U7WNA5";
          rocinante = "RMKDHFZ-P6LQ5NT-OXRSEGM-5AKMNDZ-LQNUVY2-KKWQZV3-6Q2YBM5-LZALDQQ";
        };
      };

      # The person's username, on every host and in the services that keep
      # an account for them (ntfy, File Browser).
      user = "jorrit";

      # Where rocinante keeps the voice memos dapple archives, relative to
      # the home directory: the notes dapple writes link there
      # (voice-memos.nix, file-sync.nix).
      voiceMemos = "Audio/Voice memos";
    };

  };
}
