# loop

You write a ticket. A Claude session picks it up, does the work, and writes back what came of it.

loop is the small program in between. It watches a kanban board, and when a ticket needs work it opens
one session for it on the right machine. It has no opinion about the work: what to do stands in the
ticket, and how to do it is the model's business.

```
   you ──► agentboard ◄──── loop ────► desk
             tickets                    │  one tab for each ticket
                ▲                       ▼
                └────── results ───── Claude
```

- [agentboard](https://github.com/backmeupplz/agentboard) holds the tickets, the questions and the results.
- [desk](https://github.com/purplenoodlesoop/desk) runs the sessions, on one machine or on several, and
  shows them to you live.
- loop connects the two.

## What it does

1. **Seats.** A ticket in Todo that nobody holds gets a session, as long as its machine has room. Urgent
   work comes first, then checks, then yours, then what loop found by itself.
2. **Keeps.** A ticket has one session for its life. Its result can be checked by a fresh one.
3. **Tells.** What you write on a ticket reaches its session. Take the ticket away, and the session stops.
4. **Gives back.** Answer a question in You, and the ticket returns to its session. One that waits for
   another ticket or for a time returns by itself.
5. **Lets go.** A session that stops without finishing is reminded once, then the ticket is free for a new
   one. When two give up, the ticket comes to you.
6. **Rests.** A machine that is away, or nearly out of its plan, gets nothing new.
7. **Gives way.** What loop found by itself hands its seat over while work of yours waits for one.

That is all of it. The board is the only memory, so loop and every session can be restarted at any moment.

## Using it

| Column | |
|---|---|
| **Todo** | Work to do. A ticket here starts at once. |
| **You** | A question for you. Answer with a comment. |
| **Waiting** | For another ticket (`Waits on: #12`) or a time (`Waits until: 2027-01-08T09:00Z`). |
| **Check** | A fresh session looks at the result before it lands. |
| **Done** | It is there and works. |

Everything a session is told is in [`prose/`](./prose), under 1,000 words. Read it before you run loop:
sessions work with every permission, so the machine and its accounts are what limits them. Give loop an
account of its own that can reach only what it may change.

Before building, the session writes a few observable outcomes under `Done when:`.
Only the owner can explicitly exempt a trivial change from Check. The checker compares
those outcomes with the request and tries them before reading the author's tests and
reasoning. After two returns the checker says how the owner's words and the project's rules settle it;
the owner is asked only what those do not answer, and at a fifth return. Subagents may read and review only.

A large goal with independent parts stays on one coordinating ticket. Each part gets
its own ticket, boundaries and outcome. The coordinator waits for the parts with
`Waits on: #12, #13`, integrates them and sends the whole result to Check.
These are instructions to sessions. The scheduler does not interpret the work.

## Setting it up

You need a Linux machine with NixOS, and Claude Code, `claude`, on the PATH of the account that is to
run the sessions, signed in there with a claude.ai subscription. The flake of the machine takes three
inputs:

```nix
loop.url = "github:purplenoodlesoop/loop";
desk.url = "github:purplenoodlesoop/desk";
agentboard.url = "github:backmeupplz/agentboard";
```

And the machine gets this module, with `inputs` among its `specialArgs`:

```nix
{ config, inputs, pkgs, ... }:
{
  imports = [
    inputs.agentboard.nixosModules.default
    inputs.desk.nixosModules.default
    inputs.loop.nixosModules.default
  ];

  users.users.worker.isNormalUser = true;    # runs desk, loop and the sessions

  services = {
    agentboard.enable = true;
    loop = {
      enable = true;
      package = inputs.loop.packages.${pkgs.stdenv.hostPlatform.system}.loop;
      user = "worker";
      model = "claude-opus-5-6";
      cap = 3;                               # sessions at once
      board = {
        url = "http://127.0.0.1:3000";
        keyFile = "/etc/loop/board.key";     # the key of an agent user called loop
      };
    };
    desk = {
      enable = true;
      user = "worker";
      sessionEnvironment = {
        AGENTBOARD_URL = config.services.loop.board.url;
        LOOP_WORK = "${config.services.loop.stateDir}/work";
      };
      sessionSecrets.AGENTBOARD_KEY = config.services.loop.board.keyFile;
    };
  };

  # Sessions reach the board with agentboard's `kb`.
  environment.systemPackages = [ config.services.agentboard.package pkgs.git ];
}
```

The board prints the link that makes your account on it: `journalctl -u agentboard`. Then:

1. On the board, rename the column To Do to Todo, and add You, Waiting and Check. Done is there. loop
   looks at no others.
2. Make an agent user `loop`, and put its key into `/etc/loop/board.key`, readable by `worker` alone.
3. `systemctl restart deskd`, which reads the key only when it starts.
4. Write a first ticket in Todo: *"Say how long this machine has been up, in a comment."*

If the ticket stays in Todo, `journalctl -u loop` says why: `claude` is not signed in on that account,
for instance.

More machines, other agents than Claude Code, and every option: [`SPEC.md`](./SPEC.md) and
[`nixos/module.nix`](./nixos/module.nix).

## It stays small

An earlier loop had rules for everything: hand-off forms, proofs, budgets, hooks, 13,000 words of
instructions. The models had outgrown them, and the rules only made it rigid. This one is about 1,700
lines and has none. When something goes wrong, the first question is whether one sentence in `prose/`
helps, and not which feature is missing. Please open an issue before you build one.

## Working on it

loop is written in [Kelp](https://github.com/purplenoodlesoop/kelp), a functional language whose
signatures say what a function may touch. `Core/` decides and touches nothing, `Desk/` speaks to the
machines, `Daemon/` acts.

```sh
nix develop            # a shell with kelp
nix build .#check      # the errors of all modules
nix flake check        # everything, as CI does; on Linux also this setup, in a virtual machine
```

## Licence

MIT
