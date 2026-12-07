{
  description = "Example nix-darwin system flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts.url = "github:hercules-ci/flake-parts";
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    nixos-apple-silicon = {
      url = "github:nix-community/nixos-apple-silicon";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    xremap-flake = {
      url = "github:xremap/nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # starship-jj = {
    #   url = "gitlab:lanastara_foss/starship-jj";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };
    asana-omnifocus-sync = {
      url = "github:muramasa64/asana-omnifocus-sync";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nihongo = {
      url = "github:muramasa64/nihongo/local-main";
      flake = false;
    };
    work-inbox = {
      url = "github:muramasa64/work-inbox";
      flake = false;
    };
  };

  outputs = {
     flake-parts,
     ...
  }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } {
      debug = true;
      systems = [
        "aarch64-darwin"
      ];

      flake = let
        mkDarwinSystem = { hostname, username, system ? "aarch64-darwin" }:
          inputs.nix-darwin.lib.darwinSystem {
            specialArgs = {
              inherit inputs hostname username;
            };

            modules = [
              { nixpkgs.hostPlatform = system; }
              ./hosts/${hostname}/default.nix
              ./modules/darwin/home-manager.nix
              inputs.nix-homebrew.darwinModules.nix-homebrew
              inputs.home-manager.darwinModules.home-manager
              inputs.nix-index-database.darwinModules.nix-index
            ];
          };

        # asahi = false is for hosts that are not Apple Silicon hardware (the UTM VM)
        mkNixosSystem = { hostname, username, system ? "aarch64-linux", asahi ? true }:
          inputs.nixpkgs.lib.nixosSystem {
            specialArgs = {
              inherit inputs hostname username;
            };

            modules = [
              { nixpkgs.hostPlatform = system; }
              ./hosts/${hostname}/default.nix
              ./modules/nixos/home-manager.nix
              inputs.home-manager.nixosModules.home-manager
            ]
            ++ inputs.nixpkgs.lib.optional asahi inputs.nixos-apple-silicon.nixosModules.default
            ++ [
              inputs.nix-index-database.nixosModules.nix-index
            ];
          };
      in {
        # sudo darwin-rebuild build --flake .#test
        darwinConfigurations = {
          "test" = mkDarwinSystem {
            hostname = "test";
            username = "kazuhiko";
          };

          "work" = mkDarwinSystem {
            hostname = "work";
            username = "isobe";
          };

          "home" = mkDarwinSystem {
            hostname = "home";
            username = "kazuhiko";
          };

        };

        # nixos-rebuild build --flake .#air-nixos
        nixosConfigurations = {
          "air-nixos" = mkNixosSystem {
            hostname = "air-nixos";
            username = "kazuhiko";
          };

          # UTM VM on a Mac: the same niri and Noctalia as air-nixos, without the Asahi parts
          "air-nixos-vm" = mkNixosSystem {
            hostname = "air-nixos-vm";
            username = "kazuhiko";
            asahi = false;
          };
        };
      };
    };
}
