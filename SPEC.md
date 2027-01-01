# Loop

When a ticket on the board needs work, loop opens a session for it on the right machine. The board
is all that is remembered; loop and any session can stop at any moment and nothing is lost.

## What the program does

1. **Seat.** An unassigned ticket in a column that is worked on gets a session, if its machine has
   room: what is urgent and repairs of `main`, then checks, then what the owner asked for, then what
   loop's own sessions found; among equals the older. One number says how much room a machine has.
2. **Keep.** A ticket has one session, in one tab of desk, until that has grown long: at a quarter of
   what it can keep in mind, or sooner where the host says so, it is told to finish its piece and to leave the rest, written down on the
   ticket, to a fresh one. A check has a fresh one, and is brought to its end.
3. **Tell.** What somebody writes on the ticket reaches its session, also in the middle of its work.
   Taking the ticket away stops it.
4. **Give back.** A comment of the owner on a ticket in You sends it back to its session, and so does
   one marked `For the session:`, by which anybody says that the question has settled itself. A ticket in
   Waiting goes back when the ticket or the time that it waits for has come. One with the line
   `Waits for work: 30 min` goes back when it has rested as long and a session works on another ticket:
   it is the one whose session looks after the others.
5. **Let go.** A session that ends its turn with the ticket still in hand is told once more. When it
   ends again, or does not move for an hour (four while it is at work: one command may take as long),
   the ticket is free for a new one. When two sessions in a row let it go and left no progress, it goes
   to You, with what was last said of it and the question whether to go on.
6. **Rest.** A machine that cannot be reached, or whose plan is nearly used up, gets nothing new.
7. **Give way.** While the owner's work waits for a seat, a session on what loop found by itself is asked
   for its own. It hands its ticket over when nothing is lost by it, and the ticket comes back when there is room.

It never reads what a ticket or a comment means, only the marks that this page names, and it refuses nothing that a session writes.

## The board

| Column | Slug | |
|---|---|---|
| Todo | `todo` | Work for a session: a question, a change, something to do on a machine. |
| You | `you` | Only the owner can go on. |
| Waiting | `waiting` | For another ticket, or until a time. |
| Check | `check` | A fresh session looks at the result. |
| Done | `done` | It is there and works, deployed where the project deploys. |

The board makes the slug from the name, so the names are these. Sessions sit in Todo and in Check.
A ticket in Waiting has a line in its body, `Waits on: #12, #34` or `Waits until: 2026-12-24T18:30Z`,
and goes back to the column that it came from, as one in You does: Todo when there is none. All its
lines have to have come; a deleted ticket holds nothing up; one without a line stays until somebody
moves it. What loop asked for its seat has the line `Waits for room`, and goes back when it has rested for
half an hour and its machine has a seat that nobody waits for, or at once when it is the owner's by then.
With the line `No waiting` in its body, which is the owner's to write, it goes back at once.

## What a session is told

[`prose/session.md`](./prose/session.md) to all, [`todo.md`](./prose/todo.md) or
[`check.md`](./prose/check.md) by the column, and [`agent.md`](./prose/agent.md) in an agent over ACP.
Together under 1,000 words, which a test holds. A rule belongs there only when it holds for every
project; what is true of one project or one machine stands in its own `CLAUDE.md`.

Before building, the session writes a few observable outcomes under `Done when:`.
Only the owner can explicitly exempt a trivial change from Check. The checker compares
those outcomes with the request and tries them before reading the author's tests and
reasoning. After two returns the checker says how the owner's words and the project's rules settle it;
the owner is asked only what those do not answer, and at a fifth return. Subagents may read and review only.

`Waits until:` is for a time that is known to matter: a market's opening, a date that somebody gave. When
something outside is broken and nobody knows until when, the work goes on to Check, with what could not be
seen and why it does or does not matter to this change. Only when the change could break the step that
nobody can see does it wait, and then the line says for what, beside the time at which it looks again, an
hour away at most. The checker lands what such a step cannot touch.

A large goal with independent parts stays on one coordinating ticket. Each part gets
its own ticket, boundaries and outcome, and the line `Part of: #11`, by which loop knows whose it is. The coordinator waits for the parts with
`Waits on: #12, #13`, integrates them and sends the whole result to Check.
These are instructions to sessions. The scheduler does not interpret the work.

---

The rest is for whoever changes loop.

## How it works

One task owns who works on what (`Daemon/Engine`). Whatever happens, it looks at the open columns and
at the machines' tabs, and does what follows. What it is told is only that there is something to
look at: the board's stream is not even read. So there is one way to start, to go on and to recover
from anything missed. It is told by the board's stream, whose content but for the kind of line is not
read, and by the machines' deskds; it asks nobody again and again. What only time brings, it looks for
when that time comes: a session that has done nothing for too long or is due for relief, a time that a
ticket in Waiting waits for, and after a look at which something failed 5 seconds, then twice as long
each time, up to 5 minutes. The board says every 25 seconds that it is there; when it says nothing for
a minute, or its stream ends, Loop opens it again and looks once.

- **Whose ticket it is.** A session has its ticket while the user `loop` holds it in the column where
  the session got it. All sessions write as `loop`. When the ticket is gone, the last who moved or
  assigned it decides: the session itself, then it is left to finish, or somebody else, then its turn
  is stopped.
- **Writing on the board** is a compare-and-set: loop reads the ticket, compares column and holder,
  and sends `if_column`. The board cannot compare the holder. Somebody who takes the ticket in that same
  moment is seen at the next look. loop also sends `if_entry`, the event since which the ticket is in its
  column, for a board that compares it. agentboard as it is published does not, so there a ticket that
  left and came back in that same moment counts as one that stayed.
- **Priority** is a field of the ticket, `priority`, where `urgent` goes first. agentboard as it is
  published has none.
- **Whose work it is** (`Core/Origin`). Loop found a ticket by itself when loop's user made it and nothing
  of the owner's is in it: nothing that a human did, and neither in its body nor in a comment the words
  that an assistant passes on, which begin `**<name>**, through <assistant>:`. No find is what is urgent, what
  has a line `Repairs main:`, what a ticket that is no find waits for, and what is `Part of:` one that is no
  find or not open. When in doubt it is the owner's. The pages are read for it only when a machine has
  fewer seats than tickets that wait.
- **Giving way.** As many finds are asked as tickets of the owner's wait for that machine, less those that
  leave already; the one that sits longest first, each once (label `gives-way`), and none in its first half
  hour or in a check. Loop stops nobody for it: the session ends what runs, writes down where it stands and
  hands over, or finishes when little is left. So half an hour lies at least between any two turns of it.
- **What only waits for a build** keeps its seat. The queue for a machine's build slot is the machine's own,
  loop does not hear of it, and cannot know which ticket needs the slot: seats given beyond `cap` would
  only make the queue longer. `cap` is the number for that.
- **What waits for a seat** is in the file `queue.json` in loop's folder, written anew when it changes, so
  that another program of the host can follow it: for each ticket the `machine` (`null` for loop's own), the
  tickets `before` it, those `seated` there, and the `hold`: `AllTaken`, `AtRest` or `NotThere`. The board
  does not say this, and a comment for each change would be noise there.
- **Room** counts the tickets in Todo and Check that `loop` holds, by the machine of their main
  project. Check goes before Todo, since it is short and ends what is nearly done.
- **A restart.** Tickets that loop holds are found again by the labels of their tabs. A tab that works
  is left alone, one that is idle is told to go on, and as long as the machine is away nothing is
  decided. The label `heard` says how far the session knows the ticket's events.
- **A late answer.** A deskd that does not answer in time may have done what it was asked: a message
  begins a turn, and a tab opens, before Claude Code has started and deskd answers. So the ticket stays
  in loop's hands, the machine counts as away until its workspace is read again, and then the ticket's
  tab is looked for by its labels. One that works has the ticket, or is stopped when somebody took the
  ticket away; one that is idle is told again. Where there is none, it may still come for two minutes,
  and only then another is opened. A refusal is an answer: the tab is gone, and the ticket gets a new one.
- **A check is over** when its ticket has gone elsewhere than to You or Waiting since it sat down, by the
  ticket's events. The next check is a fresh session, also when the label that hides the tab of the one before
  is not seen yet.
- **What waits in a queue.** What is said to a tab may be read only when its turn ends, and a queue
  outlives the session's hold on its ticket. So when a ticket leaves a session, in whatever way, loop takes
  out of the tab's queue what it said about that ticket, before another session opens. It knows its own
  messages by how they begin; what others said stays. A session that is in a turn, by what deskd says at
  that moment, is not told that a ticket is its own again: it has the ticket, hears what is new on it, and
  is told so when its turn ends.
- **Who is heard.** What others than `loop` do on a ticket reaches its session. All sessions write as
  `loop`, so what one of them writes on the ticket of another is handed over when it has the mark
  `For the session:`.
- **Two in a row** are read from the ticket's events: loop's comment on the first is there, and since
  then nobody but `loop` did anything on the ticket, nothing moved it, and no comment began `Progress:`. A session counts when it
  ran, and then ended or stood still. One that could not be opened, never began, was cut short by an
  error, a limit or a stop, or ended while its machine was away, leaves no comment and does not count.
- **A session that is let go** is stopped and never continued (label `continue: no`), and its machine
  gets nothing new until its use is read again, two minutes at most: what stopped one session may stop
  the next, and must not do so in a circle.

- **A quarter** is where a fresh session costs less than going on, since each step pays for all that the
  session keeps in mind. It is told
  once (label `relieved`), and not in its first hour: a long ticket fills a session as it is read. It keeps the ticket until it hands it on, and gets it back no more.
  It is left to end the turn in which it did (label `last-turn`, when that turn began). One that is in a
  later turn while another session has the ticket is stopped, whatever woke it. deskd tells when a tab's
  turn began, so loop hears of the next one also when it follows without a pause.

- **Where each request costs**, an agent has a limit of its own (`agent.full`), and its sessions twenty
  minutes at least. Measured in Kiro, 126 sessions and 11,000 requests in December 2026: a request costs
  0.56 credits at first, 0.75 at 10 %, 1.1 at 20 %, 1.4 at 30 % and 1.8 at 40 %, and adds a quarter of a
  percent. Until its first change a session took 28 requests and 18 credits in the middle. Where a fresh one
  needs 20 requests to go on, the sum is least at 18 to 21 %; with 12 sooner, and with 28 later. So
  what it is handed matters more than the limit: it is told to read the ticket's body, the owner's words, what
  was decided and the last three comments, and not the whole timeline, which was a third of all that
  sessions read at their start.
- **Waiting** costs a request for each look. Kiro has no limit on a command that we know of (one ran 47
  minutes), so there one command waits for the end of a run. After more than five minutes the next request costs about
  twice, which is less than two looks. Loop takes it for standing still after eight hours there, and
  not after four, since the command waits for its turn to build as well.
- **What it cost** is in `costs.json` in loop's folder, for Kiro, the one agent that we know to tell it. Kiro
  writes two files of a session when a turn is over, and deskd does not pass on what is in them. So
  then a shell on that machine, off the screen and closed at once, reads them (`Desk/Kiro`), and deskd tells when it
  has ended. For each session there are the ticket, its column, whether it went on where another had grown
  long (`isGoingOn`), the requests and credits of each day, how full it got, and its `beginning`: the requests
  and credits until it first changed something, which is what a fresh one costs. By these `full` is set. Before
  there was a limit, a session after a hand-over took 15 requests and 10 credits in the middle, 24 and 19 on
  average, over 34 of them. The last thousand sessions are kept, and a turn that ends while loop or the machine
  is away is counted when the session's next one ends. Over `dailyCredits` on a day, the ticket gets one
  comment that begins `Tell:`, and nothing is stopped.
- **What fills a session in Kiro**, by letters, in the same sessions: files and `git diff` a third, the
  commands that it writes itself a sixth, whole tickets an eighth, its thoughts a tenth. The opening is small, 1.3 %
  of what it can keep: loop's instructions a tenth of that, and the rest Kiro's own, its tools, and the
  steering files of that machine.

## Desk

A session is a tab of [deskd](https://github.com/purplenoodlesoop/desk), on the machine that the
project names in `<project>.machine` beside its clone here (one word; without one, this machine).
Desk reads the labels `source: loop`, `ticket`, `role`, `link` and `hidden`; tabs of tickets that are
done are hidden, and those of checks that sent the ticket back.

- Programs speak HTTP/1.1, on the port after the app's, or on `deskd-http.sock`.
- A tab is opened off the owner's screen. Adding a project that deskd already lists would show it. A
  project that is not cloned yet is kept under the folder of all clones.
- deskd sends its whole workspace when a tab begins or ends its work. Work in the background and a
  question to the owner count as work. A session that is just starting looks idle, so a turn has ended
  only when it was seen at work before. Between a turn and the next message in the queue a tab is idle
  for a moment, so loop reads the workspace once more before it believes an end.
- A session moves when deskd tells of a new item in its conversation. An item of the kind `notice` or
  `interrupted`, or the turn state `failed`, says that something cut it short: deskd has no other sign
  for an error of the provider, a limit, or a stop by hand or by deskd. A command that says nothing for
  four hours counts as standing still.
- An interrupt answers when the turn has ended, so it runs beside the rest.
- What is said into a turn is read at once by Claude Code, whose command goes on in the background, and
  by Kiro when the command that runs is over. It is in the tab's queue until then. Another agent reads it
  when its turn ends.
- After a loss loop asks for the last event once more: deskd answers at once with it, or says that
  events were missed. A machine that sleeps never ends its stream, so its use of the plan is read every
  two minutes, and no answer within 15 seconds is a loss.
- When deskd restarts it tells the sessions that it cut short to go on.
- The use of the plan is the fullest of its windows, and all of it when deskd stops sending. A machine
  whose sessions run in an agent (`machines.<name>.agent`, Kiro for instance) does not rest by it: the
  agent takes nothing from it. The agent gets the instructions with its first message.
- Sessions have the environment of their machine's login shell: `kb`, `AGENTBOARD_URL`,
  `AGENTBOARD_KEY`, `LOOP_WORK`, `LOOP_SKILLS`. The key is in no argument, no journal and no file of
  loop's. A session loads the machine's own settings, hooks and skills.

## Configuration

`nixos/module.nix`, `services.loop`; each option says what it is. `cap` is the room of this machine and
of each that names none; `deskd.restPercent` the use at which a machine rests; `dailyCredits` what a day may take before the owner is told; `machines` the others, each
with the file of the key that its deskd knows this machine by (`keyFile`, from `deskd key <address>`).
`services.loop.instances.<name>` is another loop on the same host, with its own account, state, board
and unit `loop-<name>`. deskd has to run as loop's user.

What sessions are told comes with the package's sources, so a change to it needs a deploy, and holds
for sessions that open after it. With `skillsRepo` set, there is a clone of that repository, brought to
its default branch before each new session, which finds it by `LOOP_SKILLS`.

## Checks

`nix flake check`: the decisions (`Core`), the engine against a board and machines in memory
(`Daemon/EngineTests`), the program over sockets (`Daemon/RunningTests`, `Desk/DesksTests`), the module,
that `Desk/V1` fits desk's `.proto` files (`nix run .#generate`), and on x86_64-linux the trial
(`nix/trial.nix`): a virtual machine with the module that stands in the README, agentboard as it is
published and desk, where `nix/claude.py` stands in for Claude Code. It needs KVM.

### Restricted board access

A machine in `services.loop.scopes` runs the projects in its explicit grant. Its grant takes
precedence over host files. A file can route further work there, but cannot give the worker access.
Loop checks every project and reads the ticket with that worker's board key as Loop's user before
assigning it. A refusal, including a scoped 404, leaves it alone. Other tickets can take the seat.
Claims and returns use the same restricted credential and require the board's `ticket_last_guard`
capability. The board checks `if_last` against the most recent event in the write transaction.

For an unassigned ticket on a single project, the configured reporting agent can move it from Todo
or Check to Waiting and comment exactly `Waits for board access: <project>`. Only that pair of
events counts, with no later activity or body wait. A host may recognise an older exact comment
by the SHA-256 of its prefix before the project name and final period. On the next board or machine
event or restart, Loop returns it to the prior column only if the worker sees the same page.
