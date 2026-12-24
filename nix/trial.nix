# What somebody gets who does as the README says: a machine with its module, the board as its authors
# publish it, and desk. Only Claude Code is another, `claude.py`.
{
  pkgs,
  lib,
  inputs,
  ...
}:
let
  # The README's own module, so that it cannot say anything that was not tried.
  blocks = lib.splitString "```nix\n" (builtins.readFile ../README.md);
  isModule = lib.hasPrefix "{ config, inputs, pkgs, ... }:";
  module = lib.head (lib.splitString "```" (lib.findFirst isModule "" blocks));
in
{
  flake.output.checks = lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
    trial = pkgs.testers.runNixOSTest {
      name = "loop-trial";
      node.specialArgs.inputs = {
        inherit (inputs) agentboard desk;
        loop = inputs.self;
      };
      nodes.machine = {
        imports = [ (import (builtins.toFile "readme.nix" module)) ];
        users.users.worker.packages = [
          (pkgs.writers.writePython3Bin "claude" { doCheck = false; } ./claude.py)
        ];
        virtualisation.memorySize = 2048;
      };
      testScript = builtins.readFile ./trial.py;
    };
  };
}
