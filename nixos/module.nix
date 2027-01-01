own:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkEnableOption
    mkMerge
    mkOption
    types
    ;
  cfg = config.services.loop;

  # One instance's units: the main one is `loop`, a named one `loop-<name>`.
  instanceFor =
    unit: cfg:
    let
      skillsClone = "${cfg.stateDir}/skills";
    in
    {
      services = {
        ${unit} = {
          description = "loop: agents working tickets off an agentboard";
          wantedBy = [ "multi-user.target" ];
          wants = [ "network-online.target" ];
          after = [
            "network-online.target"
            "agentboard.service"
          ];
          # A host may give this PATH and this environment to deskd's sessions too.
          path = [
            pkgs.bash
            pkgs.coreutils
            pkgs.git
            pkgs.gh
            pkgs.jq
            pkgs.nix
            pkgs.ripgrep
            pkgs.systemd
          ]
          ++ cfg.sessionPackages;
          environment = {
            HOME = config.users.users.${cfg.user}.home;
            __NIXOS_SET_ENVIRONMENT_DONE = "1";
            LOOP_BOARD_URL = cfg.board.url;
            LOOP_BOARD_KEY_FILE = cfg.board.keyFile;
            LOOP_BOARD_LINK = if cfg.board.link == null then cfg.board.url else cfg.board.link;
            LOOP_PROSE = "${../prose}";
            LOOP_PROJECTS = "${cfg.stateDir}/projects";
            LOOP_WORK = "${cfg.stateDir}/work";
            LOOP_QUEUE = "${cfg.stateDir}/queue.json";
            LOOP_COSTS = "${cfg.stateDir}/costs.json";
            LOOP_MODEL = cfg.model;
            LOOP_CAP = toString cfg.cap;
            LOOP_DESKD = cfg.deskd.socket;
            LOOP_SCOPES = builtins.toJSON cfg.scopes;
            LOOP_MACHINES = builtins.toJSON cfg.machines;
            LOOP_REST_PERCENT = toString cfg.deskd.restPercent;
          }
          // lib.optionalAttrs (cfg.dailyCredits != null) {
            LOOP_DAILY_CREDITS = toString cfg.dailyCredits;
          }
          // lib.optionalAttrs (cfg.skillsRepo != null) { LOOP_SKILLS = skillsClone; };
          preStart = ''
            mkdir -p ${cfg.stateDir}/projects ${cfg.stateDir}/work
          ''
          + lib.optionalString (cfg.skillsRepo != null) ''
            [ -d ${skillsClone}/.git ] || git clone --quiet ${lib.escapeShellArg cfg.skillsRepo} ${skillsClone}
          '';
          serviceConfig = {
            ExecStart = "${cfg.package}/bin/loop run";
            User = cfg.user;
            Restart = "always";
            RestartSec = 5;
            KillMode = "control-group";
          };
        };
      };

      tmpfiles = [
        "d ${cfg.stateDir} 0750 ${cfg.user} users - -"
      ];
    };

  # What every instance is configured with: the main one at
  # `services.loop`, each other one at `services.loop.instances.<name>`.
  instanceOptions = self: stateDir: stateDirText: {
    enable = mkEnableOption "loop: Claude sessions working tickets off an agentboard, one for each";

    package = mkOption {
      type = types.package;
      default = (own pkgs).loop;
      defaultText = lib.literalMD "that of this flake";
      description = "The loop package, whose program `loop run` is.";
    };

    user = mkOption {
      type = types.str;
      description = "The account loop runs as, which has to be that of this machine's deskd: its git identity and GitHub credentials are the sessions'.";
    };

    stateDir = mkOption {
      type = types.path;
      default = stateDir;
      defaultText = lib.literalExpression stateDirText;
      description = "Holds the clones of the skills and of the projects, and the worktrees.";
    };

    board = {
      url = mkOption {
        type = types.str;
        default = "http://127.0.0.1:3000";
        description = "The agentboard whose tickets loop works.";
      };

      keyFile = mkOption {
        type = types.str;
        default = "/etc/loop/board.key";
        description = "The API key of loop's agent user on that board.";
      };

      link = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "The board's address as the owner opens it, for the links on deskd tabs; `url` when unset.";
      };
    };

    skillsRepo = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "https://example.org/skills";
      description = "A repository of skills for all sessions, `skills/<name>/SKILL.md` in it, cloned and kept at its default branch; none when null.";
    };

    deskd = {
      socket = mkOption {
        type = types.str;
        default = "/var/lib/desk/deskd-http.sock";
        description = ''
          This machine's deskd, its programs socket (`<DESK_HOME>/deskd-http.sock`).
          The socket is deskd's user's alone, so deskd runs as this instance's user. Its sessions get that
          user's login-shell environment, which is how `kb`, the board key (`AGENTBOARD_URL`,
          `AGENTBOARD_KEY`), `LOOP_WORK` and `LOOP_SKILLS` reach them, never through an argument.
        '';
      };

      restPercent = mkOption {
        type = types.numbers.between 1 100;
        default = 70;
        description = "A machine whose deskd reports a usage window at this percent of its limit gets nothing new.";
      };
    };

    scopes = mkOption {
      default = { };
      description = "Restricted board access by machine. Listed projects route there even without a host file.";
      type = types.attrsOf (
        types.submodule {
          options = {
            keyFile = mkOption {
              type = types.str;
              description = "Path to the worker's board key, read for each access check.";
            };
            projects = mkOption {
              type = types.listOf types.str;
              description = "The host's explicit list of projects for this machine.";
            };
            reporter = mkOption {
              type = types.str;
              description = "The agent allowed to report a wait solely for board access.";
            };
            legacyDigest = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Optional SHA-256 of a previous exact access-only comment template.";
            };
          };
        }
      );
    };

    machines = mkOption {
      default = { };
      example = lib.literalExpression ''{ work = { address = "192.0.2.7:7741"; projects = "/srv/projects"; }; }'';
      description = "Other machines that run sessions, by the name a project's `<project>.machine` host file gives. A project without one runs on this machine.";
      type = types.attrsOf (
        types.submodule {
          options = {
            address = mkOption {
              type = types.str;
              description = "The address of the machine's deskd, as its `services.desk.listen` names it; loop speaks to the next port.";
            };
            projects = mkOption {
              type = types.str;
              description = "Where that machine keeps the projects' clones.";
            };
            keyFile = mkOption {
              default = null;
              example = "/var/lib/loop/work.key";
              description = ''
                The key that the machine's deskd knows this one by, from
                `deskd key <address>`; the file is loop's account's alone. null when
                that deskd asks for none.
              '';
              type = types.nullOr types.str;
            };
            cap = mkOption {
              default = null;
              example = 3;
              description = "How many tickets that machine works on at once; null for as many as `cap`.";
              type = types.nullOr types.ints.positive;
            };
            agent = mkOption {
              default = null;
              example = {
                id = "kiro";
                model = "claude-opus-5.5";
                effort = "high";
                full = 18;
              };
              description = "The agent that machine's sessions run in instead of Claude Code: its id among deskd's agents, and the model and effort each starts with. The machine's Claude usage does not rest them.";
              type = types.nullOr (
                types.submodule {
                  options = {
                    id = mkOption {
                      type = types.str;
                      description = "The agent's id in deskd (`kiro`).";
                    };
                    model = mkOption {
                      type = types.str;
                      description = "The model each session starts with, as the agent names it.";
                    };
                    effort = mkOption {
                      type = types.str;
                      description = "The effort each session starts with (low, medium, high, xhigh, max).";
                    };
                    full = mkOption {
                      default = null;
                      example = 18;
                      description = "How full a session's context may get, in percent, before it leaves the rest of its ticket to a fresh one, after twenty minutes at the earliest; null for a quarter and an hour. For an agent whose every request costs by its context.";
                      type = types.nullOr (types.ints.between 5 90);
                    };
                  };
                }
              );
            };
          };
        }
      );
    };

    model = mkOption {
      type = types.str;
      description = "The model of the sessions in Claude Code.";
    };

    cap = mkOption {
      type = types.ints.positive;
      default = 3;
      description = "How many tickets this machine works on at once, and each of `machines` that names no `cap`.";
    };

    dailyCredits = mkOption {
      type = types.nullOr types.ints.positive;
      default = null;
      example = 3000;
      description = "How many credits the sessions may take on a day before the owner is told, once a day; nothing is stopped for it. Only Kiro tells its credits.";
    };

    sessionPackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Packages on the PATH of loop's unit, which the host may give to deskd's sessions.";
    };

  };

  instances =
    lib.optional cfg.enable (instanceFor "loop" cfg)
    ++ lib.mapAttrsToList (name: instance: instanceFor "loop-${name}" instance) (
      lib.filterAttrs (_: instance: instance.enable) cfg.instances
    );
in
{
  options.services.loop = instanceOptions cfg "/var/lib/loop" ''"/var/lib/loop"'' // {
    instances = mkOption {
      default = { };
      description = "Further instances, each with its own account, state directory, board and unit (`loop-<name>`). They share nothing with the main one.";
      type = types.attrsOf (
        types.submodule (
          { name, config, ... }:
          {
            options = instanceOptions config "/var/lib/loop-${name}" ''"/var/lib/loop-<name>"'';
          }
        )
      );
    };
  };

  config = {
    systemd.services = mkMerge (map (instance: instance.services) instances);
    systemd.tmpfiles.rules = lib.concatMap (instance: instance.tmpfiles) instances;
  };
}
