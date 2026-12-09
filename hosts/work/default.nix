{ pkgs, hostname, username, ... }:
{
  imports = [
    ../../modules/darwin/common.nix
  ];

  security.pki.certificateFiles = [
    ../../config/certs/nscacert.pem
    ../../config/certs/aurascape-root-r1.pem
  ];

  nix.settings = {
    max-jobs = 18;
    ssl-cert-file = /etc/ssl/certs/ca-certificates.crt;
  };

  # Builds the nixos-apple-silicon kernel (no binary cache) for air-nixos.
  # The VM disk is a sparse qcow2; an existing /var/lib/linux-builder/nixos.qcow2
  # keeps its old size until it is deleted.
  nix.linux-builder = {
    enable = true;
    maxJobs = 4;
    config = {
      virtualisation.cores = 12;
      virtualisation.darwin-builder.memorySize = 24 * 1024; # MiB
      virtualisation.darwin-builder.diskSize = 100 * 1024; # MiB
    };
  };

  system.defaults.dock = {
    persistent-apps = [
      { app = "/System/Applications/Mail.app"; }
      { app = "/System/Applications/Calendar.app"; }
      { app = "/System/Applications/Reminders.app"; }
      { app = "/System/Applications/Home.app"; }
      { app = "/Applications/Reeder.app"; }
      { app = "/Applications/Firefox.app"; }
      { app = "/Applications/Firefox Developer Edition.app"; }
      { app = "/Applications/Firefox Nightly.app"; }
      { app = "/Applications/Nani.app"; }
      { app = "/Applications/Obsidian.app"; }
      { app = "/Applications/OmniFocus.app"; }
      { app = "/Applications/Ghostty.app"; }
      { app = "/Applications/Herdr.app"; }
      { app = "/Applications/zoom.us.app"; }
      { app = "/System/Applications/Messages.app"; }
      { app = "/System/Applications/Books.app"; }
    ];
  };

  homebrew = {
    taps = [
      "nikitabobko/tap"
      {
        name = "pingidentity/tap";
        trusted = true;
      }
    ];
    casks = [
      "bruno"
      "devtoys"
      "herdr-app"
      "microsoft-edge"
      "orbstack"
      "windows-app"
      "xca"
    ];
    brews = [
      "resterm"
      "pingone-mcp-server"
    ];
  };
}
