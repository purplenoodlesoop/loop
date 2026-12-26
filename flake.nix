{
  description = "loop — Claude sessions working tickets off an agentboard";

  # Kelp and Go's standard library come compiled from here.
  nixConfig = {
    extra-substituters = [ "https://kelp.cachix.org" ];
    extra-trusted-public-keys = [
      "kelp.cachix.org-1:GgImd5oMm+wrKKQp8CZoYwxRtiYiahs4z9EBu0Wxf9M="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    core-flake = {
      url = "github:purplenoodlesoop/core-flake/3e5c912f41d931113b1e507e54f2029582bdcd0c";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    kelp.url = "github:purplenoodlesoop/kelp/5e7ded4732ffac2fc49ac4fb0621d0a574ab69c8";
    # Its .proto files are what loop says to a deskd.
    desk.url = "github:purplenoodlesoop/desk";
    # The board of the trial (nix/trial.nix).
    agentboard = {
      url = "github:backmeupplz/agentboard";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { core-flake, ... }@inputs:
    with core-flake;
    lib.evalFlake {
      specialArgs = { inherit inputs; };

      perSystem.imports = with nixosModules; [
        tasks
        ci
        ./nix/kelp.nix
        ./nix/tasks.nix
        ./nix/module-check.nix
        ./nix/trial.nix
      ];

      topLevel.nixosModules = rec {
        loop = import ./nixos/module.nix;
        default = loop;
      };
    };
}
