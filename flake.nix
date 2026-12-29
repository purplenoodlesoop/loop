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
    core-flake.url = "github:purplenoodlesoop/core-flake";
    # Its .proto files are what loop says to a deskd.
    desk = {
      url = "github:purplenoodlesoop/desk";
      inputs.core-flake.follows = "core-flake";
    };
    # The board of the trial (nix/trial.nix).
    agentboard = {
      url = "github:backmeupplz/agentboard";
      inputs.nixpkgs.follows = "core-flake/nixpkgs";
    };
  };

  outputs =
    inputs:
    inputs.core-flake.lib.project {
      inherit inputs;
      parts = [
        ./nix/loop.nix
        ./nix/module.nix
        ./nix/trial.nix
      ];
      nixos = ./nixos/module.nix;
    };
}
