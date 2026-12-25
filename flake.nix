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
      url = "github:purplenoodlesoop/core-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    kelp.url = "github:purplenoodlesoop/kelp/026c810dc5dd9f4f872c325b2726b3f87e8d4c9d";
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
