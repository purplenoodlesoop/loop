# The program, its tests, and the messages that it exchanges with deskd.
{
  pkgs,
  lib,
  inputs,
  ...
}:
let
  inherit (inputs) kelp desk;
  inherit (pkgs.stdenv.hostPlatform) system;
  tools = kelp.packages.${system};
  # The comments of Google's messages are those of this protobuf.
  inherit (kelp.inputs.nixpkgs.legacyPackages.${system}) protobuf;

  project = kelp.lib.project {
    src = ../.;
    main = "Loop";
    systems = [ system ];
  };

  # Desk/V1 and Google, as protoc-gen-kelp writes them from desk's .proto files.
  messages =
    pkgs.runCommandLocal "desk-messages"
      {
        nativeBuildInputs = [
          protobuf
          tools.kelp
          tools.protoc-gen-kelp
        ];
      }
      ''
        mkdir "$out"
        cd ${desk}/proto
        services="claude events layout status tabs workspace"
        protoc -I . -I ${protobuf}/include --kelp_out="$out" \
          $(printf 'desk/v1/%s.proto ' $services) google/protobuf/timestamp.proto
        kelp fmt "$out"
      '';

  committed = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../Desk/V1
      ../Google
    ];
  };
in
{
  flake.packages = {
    loop = project.packages.${system}.release;
    default = project.packages.${system}.release;
  };

  flake.shell = [
    tools.kelp
    pkgs.nixfmt
    pkgs.git
  ];

  # nix build .#check, .#test.<Module> and .#doc, as in every project of Kelp.
  flake.output.legacyPackages = project.legacyPackages.${system};

  flake.output.checks = project.checks.${system} // {
    messages = pkgs.runCommandLocal "desk-messages-check" { } ''
      for part in Desk/V1 Google; do
        diff -ru ${committed}/$part ${messages}/$part || {
          echo "desk's messages changed: nix run .#messages"
          exit 1
        }
      done
      touch "$out"
    '';

    nix-format = pkgs.runCommandLocal "nix-format" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
      cd ${lib.cleanSource ../.}
      nixfmt --check flake.nix nix/*.nix nixos/*.nix
      touch $out
    '';
  };

  tasks = {
    messages = {
      description = "Write Desk/V1/ and Google/ from desk's .proto files";
      body = ''
        cd "$(git rev-parse --show-toplevel)"
        install -m 644 ${messages}/Desk/V1/*.kelp Desk/V1/
        install -m 644 ${messages}/Google/Protobuf/*.kelp Google/Protobuf/
      '';
    };

    deps = {
      description = "Bring go.mod, go.sum and vendor.hash up to date with the imports";
      body = project.apps.${system}.deps.program;
    };
  };
}
