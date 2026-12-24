# The host module, as a host with two loops evaluates it, one with skills and one without. Of NixOS
# only the module system is there, which takes the module's units as they are given.
{
  pkgs,
  lib,
  ...
}:
let
  given = lib.mkOption {
    type = lib.types.attrsOf lib.types.anything;
    default = { };
  };

  loopOf = user: {
    enable = true;
    package = pkgs.emptyDirectory;
    inherit user;
    model = "opus";
  };

  host =
    (lib.evalModules {
      specialArgs = { inherit pkgs; };
      modules = [
        ../nixos/module.nix
        {
          options = {
            systemd = {
              services = given;
              tmpfiles = given;
            };
            users = given;
          };
          config = {
            users.users = lib.genAttrs [ "loop" "second" ] (name: {
              home = "/srv/${name}";
            });
            services.loop = loopOf "loop" // {
              instances.second = loopOf "second" // {
                skillsRepo = "https://example.org/skills";
              };
            };
          };
        }
      ];
    }).config;

  inherit (host.systemd) services;
  units = lib.attrNames services;
  environment = services.loop-second.environment;
  clones = unit: lib.hasInfix "git clone" unit.preStart;
in
{
  flake.output.checks.module =
    assert lib.assertMsg (
      units == [
        "loop"
        "loop-second"
      ]
    ) "other units: ${toString units}";
    assert lib.assertMsg (
      environment.LOOP_PROJECTS == "/var/lib/loop-second/projects"
    ) "the second loop has another's projects";
    assert lib.assertMsg (
      environment.LOOP_SKILLS == "/var/lib/loop-second/skills" && clones services.loop-second
    ) "the skills are not cloned";
    assert lib.assertMsg (
      !(services.loop.environment ? LOOP_SKILLS) && !(clones services.loop)
    ) "a loop without skills has some";
    pkgs.runCommandLocal "loop-module" { } "test -s ${environment.LOOP_PROSE}/session.md && touch $out";
}
