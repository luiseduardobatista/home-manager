{
  description = "My flake config";
  nixConfig = {
    extra-substituters = [
      "https://cache.nixos.org"
      "https://nix-community.cachix.org"
      "https://pi.cachix.org"
      "https://noctalia.cachix.org"
      "https://luiseduardobatista.cachix.org"
      "https://codex-desktop-linux.cachix.org"
    ];
    extra-trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "pi.cachix.org-1:lGeoGJaZ5ZDabuRzkcD5EBTNnDM4HJ1vqeOxlWk1Flk="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "luiseduardobatista.cachix.org-1:n72Rp2wotqSy5rQ0un3RnBbWiptb9zVfGAqU8f1xqL0="
      "codex-desktop-linux.cachix.org-1:nX/xy6AdK9hQE24A8ALGjkCKj2ObFmcnemiL5Cid4nk="
    ];
  };
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixGL = {
      url = "github:nix-community/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia = {
      url = "github:noctalia-dev/noctalia-shell";
    };
    pi.url = "github:lukasl-dev/pi.nix";
    zesh = {
      url = "github:roberte777/zesh";
    };
    nix-flatpak.url = "github:gmodena/nix-flatpak/";
    enter-the-wired.url = "github:ciscosweater/enter-the-wired";
    whisper = {
      url = "github:luiseduardobatista/whisperrs";
    };
    codex-desktop-linux = {
      url = "github:ilysenko/codex-desktop-linux";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    openchamber.url = "github:openchamber/openchamber/v2.10.2";
  };
  outputs = inputs @ {flake-parts, ...}: let
    inherit (import ./caches.nix) substituters trustedPublicKeys;
  in
    flake-parts.lib.mkFlake {inherit inputs;} ({config, ...}: {
      imports = [
        inputs.flake-parts.flakeModules.modules
        ./modules
      ];

      systems = ["x86_64-linux"];

      flake = let
        system = "x86_64-linux";
        repoDir = "nix";
        pkgs = import inputs.nixpkgs {
          localSystem = {inherit system;};
          config.allowUnfree = true;
        };
        pkgs-unstable = import inputs.nixpkgs-unstable {
          localSystem = {inherit system;};
          config.allowUnfree = true;
          overlays = [
            # TODO: remover quando o go-mockery 3.8.1+ chegar ao nixos-unstable
            # (NixOS/nixpkgs#572848 / #573101). O sesh do unstable compila com Go
            # 1.27.2 e recompila o go-mockery com o mesmo Go; o mockery 3.8.0 usa
            # x/tools v0.49, que não lê export data V5 do Go 1.27.2. Mantendo o par
            # em Go 1.26.8 o formato fica consistente.
            (_final: prev: {
              sesh = prev.sesh.override {
                buildGo127Module = prev.buildGo126Module;
                go-mockery = prev.go-mockery;
              };
            })
          ];
        };
        sharedArgs = {
          inherit
            inputs
            repoDir
            pkgs-unstable
            substituters
            trustedPublicKeys
            ;
          inherit (inputs) nixGL;
        };
        homeManagerBase = [
          inputs.noctalia.homeModules.default
          inputs.pi.homeModules.default
          inputs.nix-flatpak.homeManagerModules.nix-flatpak
          ./modules/users/helpers.nix
        ];
        mkNixos = hostName: let
          hostModule = config.flake.modules.nixos.${"host-${hostName}"};
        in
          inputs.nixpkgs.lib.nixosSystem {
            inherit system;
            specialArgs = sharedArgs;
            modules = [
              hostModule
              inputs.home-manager.nixosModules.home-manager
              {
                home-manager = {
                  useGlobalPkgs = true;
                  useUserPackages = true;
                  backupFileExtension = "backup";
                  extraSpecialArgs =
                    sharedArgs
                    // {
                      isNixOS = true;
                    };
                  users.luisb = {
                    imports = homeManagerBase ++ [config.flake.modules.homeManager.${"host-${hostName}"}];
                  };
                };
              }
            ];
          };
      in {
        homeConfigurations = {
          "luisb" = inputs.home-manager.lib.homeManagerConfiguration {
            inherit pkgs;
            extraSpecialArgs =
              sharedArgs
              // {
                isNixOS = false;
              };
            modules = homeManagerBase ++ [config.flake.modules.homeManager.luis];
          };
        };
        nixosConfigurations = {
          desktop = mkNixos "desktop";
          laptop = mkNixos "laptop";
        };
      };
    });
}
