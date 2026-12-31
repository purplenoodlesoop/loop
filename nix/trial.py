import json
import re
import shlex

BOARD = "http://127.0.0.1:3000/api"


def owner(method, path, **body):
    """Asks the board as the person that it belongs to."""
    sent = shlex.quote(json.dumps(body))
    return json.loads(
        machine.succeed(
            f"curl -sS --fail-with-body -b /root/jar -c /root/jar -X {method} {BOARD}/{path}"
            f" -H 'Content-Type: application/json' -d {sent}"
        )
    )


def ticket(number):
    return owner("GET", f"tickets/{number}")


def comments(number):
    return [
        (event["user"], event["body"])
        for event in ticket(number)["events"]
        if event["type"] == "comment"
    ]


def write_ticket(title, body):
    return owner("POST", "tickets", title=title, body=body)["id"]


def comes_to(number, column):
    def is_there(_):
        now = ticket(number)
        return now["column"] == column and now["assignee"] is None

    with machine.nested(f"ticket {number} comes to {column}"):
        retry(is_there, 90)


def seats(number):
    """The tabs that the ticket got, in their order. One that is at work still goes on with it."""
    journal = machine.succeed("journalctl -u loop -o cat")
    return re.findall(rf"#{number} (\w+|goes on) in (\S+)", journal)


def desk(method, **body):
    """Asks deskd as its user."""
    sent = shlex.quote(json.dumps(body))
    asks = (
        "curl -sS --fail-with-body --unix-socket /var/lib/desk/deskd-http.sock"
        f" -H 'Content-Type: application/json' -d {sent} http://deskd/desk.v1.{method}"
    )
    return json.loads(machine.succeed(f"su worker -s /bin/sh -c {shlex.quote(asks)}"))


machine.wait_for_unit("agentboard.service")
machine.wait_for_open_port(3000)

with subtest("the board, as the README says"):
    setup = machine.wait_until_succeeds(
        "journalctl -u agentboard -o cat | grep -o 'setup=[0-9a-f]*'"
    )
    owner(
        "POST",
        "setup",
        token=setup.strip().removeprefix("setup="),
        name="ada",
        email="ada@example.org",
        password="correct horse battery",
    )
    owner("PATCH", "columns/to-do", name="Todo")
    for name in ["You", "Waiting", "Check"]:
        owner("POST", "columns", name=name)
    key = owner("POST", "users", kind="agent", name="loop")["key"]
    machine.succeed(
        "mkdir -p /etc/loop",
        f"install -m 400 -o worker /dev/stdin /etc/loop/board.key <<< {key}",
        "systemctl restart deskd",
    )
    machine.wait_for_unit("loop.service")

with subtest("a ticket in Todo comes to Done, with what sessions are promised"):
    uptime = write_ticket(
        "How long has this machine been up?",
        """
        test "$PWD" = /var/lib/loop/projects
        test -w "$LOOP_WORK"
        test -z "${LOOP_SKILLS+set}"
        git --version
        kb set 1 --column done --assignee none --comment "$(cut -d. -f1 /proc/uptime) seconds."
        """,
    )
    comes_to(uptime, "done")
    [(user, said)] = comments(uptime)
    assert user == "loop" and re.fullmatch(r"\d+ seconds\.", said), (user, said)

with subtest("a question in You is answered, and the same session goes on"):
    colour = write_ticket(
        "Paint the door",
        """
        if kb events --ticket 2 | grep -q "Blue, please"; then
          kb set 2 --column done --assignee none --comment "It is blue."
        else
          kb set 2 --column you --assignee none --comment "Red or blue?"
        fi
        """,
    )
    comes_to(colour, "you")
    owner("POST", f"tickets/{colour}/comments", body="Blue, please")
    comes_to(colour, "done")
    assert comments(colour) == [
        ("loop", "Red or blue?"),
        ("ada", "Blue, please"),
        ("loop", "It is blue."),
    ], comments(colour)
    [first, second] = seats(colour)
    assert first == second, (first, second)

with subtest("a ticket that is taken away stops its session"):
    endless = write_ticket(
        "Count the stars",
        """
        touch /tmp/counting
        sleep infinity
        kb comment 3 "All of them."
        """,
    )
    machine.wait_for_file("/tmp/counting", timeout=90)
    owner("PATCH", f"tickets/{endless}", column="you", assignee=None)
    machine.wait_until_fails("pgrep -u worker -x sleep", timeout=90)
    assert comments(endless) == [], comments(endless)

with subtest("a check is done by another session"):
    checked = write_ticket(
        "Mend the roof",
        """
        if kb show 4 | grep -q '"column": "todo"'; then
          kb set 4 --column check --assignee none --comment "Mended."
        else
          kb set 4 --column done --assignee none --comment "It holds."
        fi
        """,
    )
    comes_to(checked, "done")
    assert [said for _, said in comments(checked)] == ["Mended.", "It holds."]
    [(todo, builder), (check, checker)] = seats(checked)
    assert (todo, check) == ("todo", "check") and builder != checker

with subtest("a session that hands its ticket on twice gets no turn after its last"):
    twice = write_ticket(
        "Say it twice",
        """
        if kb show 5 | grep -q '"column": "check"'; then
          kb set 5 --column done --assignee none
          exit
        fi
        echo turn >> /tmp/turns
        kb set 5 --assignee none
        until kb show 5 | grep -q '"assignee": "loop"'; do sleep 0.2; done
        sleep 3
        kb set 5 --column check --assignee none
        sleep 5
        """,
    )
    comes_to(twice, "done")
    machine.sleep(10)
    turns = machine.succeed("cat /tmp/turns").split()
    assert turns == ["turn"], turns
    [(_, first), (goes_on, same), (check, checker)] = seats(twice)
    assert (goes_on, check) == ("goes on", "check") and first == same != checker, seats(twice)

with subtest("a relieved session that is woken after it left its ticket is stopped"):
    left = write_ticket(
        "Leave the rest",
        """
        if mkdir /tmp/first; then
          until test -e /tmp/relieved; do sleep 0.2; done
          kb set 6 --assignee none
          sleep 3
          touch /tmp/last-words
        elif mkdir /tmp/fresh; then
          until test -e /tmp/finish; do sleep 0.2; done
          kb set 6 --column done --assignee none
        else
          sleep 1000
        fi
        """,
    )
    machine.wait_for_file("/tmp/first", timeout=90)
    [(_, old)] = seats(left)
    desk("Tabs/SetLabels", tabId=old, labels={"relieved": "true"})
    machine.succeed("touch /tmp/relieved")
    # It is left to finish.
    machine.wait_for_file("/tmp/last-words", timeout=90)
    machine.wait_for_file("/tmp/fresh", timeout=90)
    desk("Claude/Send", tabId=old, text="Ticket 6 is odd.", priority="PRIORITY_NEXT")
    machine.wait_until_succeeds(
        f"journalctl -u loop -o cat | grep '^stop: #6 in {old}'", timeout=30
    )

    def is_over(_):
        state = desk("Claude/History", tabId=old, paged=True, brief=True)["state"]
        return state["turn"] == "TURN_STATE_IDLE"

    retry(is_over, 30)
    machine.fail("pgrep -u worker -fx 'sleep 1000'")
    machine.succeed("touch /tmp/finish")
    comes_to(left, "done")
    [(_, _), (todo, fresh)] = seats(left)
    assert todo == "todo" and fresh != old, seats(left)

with subtest("what waits as a relieved session hands on: loop's goes, and another's is no turn of it"):
    n = 7
    mine = write_ticket(
        "Queued at the hand-over",
        f"""
        if mkdir /tmp/q1; then
          until test -e /tmp/q-go; do sleep 0.2; done
          kb set {n} --assignee none
          sleep 5
          touch /tmp/q-last
        elif mkdir /tmp/q2; then
          until test -e /tmp/q-finish; do sleep 0.2; done
          kb set {n} --column done --assignee none
        else
          sleep 1001
        fi
        """,
    )
    assert mine == n, mine
    machine.wait_for_file("/tmp/q1", timeout=90)
    [(_, old)] = seats(n)
    desk("Tabs/SetLabels", tabId=old, labels={"relieved": "true"})
    again = f"Ticket {n} is yours again, in `todo`. Read what is new on it and go on."
    desk("Claude/Send", tabId=old, text=again, priority="PRIORITY_NEXT")
    desk("Claude/Send", tabId=old, text="The owner says hello.", priority="PRIORITY_NEXT")

    def queue():
        state = desk("Claude/History", tabId=old, paged=True, brief=True)["state"]
        return [one["text"] for one in state.get("queue", [])]

    machine.succeed("touch /tmp/q-go")
    machine.wait_for_file("/tmp/q2", timeout=90)
    after = queue()
    machine.wait_for_file("/tmp/q-last", timeout=60)
    assert after == ["The owner says hello."], after
    # The other message wakes it with no pause after its last turn, and nothing happens on the board.
    machine.wait_until_succeeds(
        f"journalctl -u loop -o cat | grep '^stop: #{n} in {old}'", timeout=30
    )
    machine.succeed("touch /tmp/q-finish")
    comes_to(n, "done")

with subtest("the export misses a column and a fresh check tries the repair"):
    export = write_ticket(
        "Export name and date",
        """
        if kb show 8 | grep -q '"column": "check"'; then
          if grep -qx name,date /tmp/report; then
            kb set 8 --column done --assignee none --comment "Both columns present."
          else
            kb set 8 --column todo --assignee none --comment "Date missing."
          fi
        elif test -f /tmp/report; then
          echo name,date > /tmp/report
          kb set 8 --column check --assignee none
        else
          kb comment 8 "Done when: the header is name,date."
          echo name > /tmp/report
          kb set 8 --column check --assignee none
        fi
        """,
    )
    comes_to(export, "done")
    assert [said for _, said in comments(export)] == [
        "Done when: the header is name,date.",
        "Date missing.",
        "Both columns present.",
    ]
    checks = [tab for role, tab in seats(export) if role == "check"]
    assert len(set(checks)) == 2, seats(export)

with subtest("an owner-exempt spelling correction needs only one session"):
    spelling = write_ticket(
        "Trivial, skip Check for this spelling correction",
        """
        kb comment 9 "Done when: the heading says Report."
        echo Report > /tmp/heading
        grep -qx Report /tmp/heading
        kb set 9 --column done --assignee none
        """,
    )
    comes_to(spelling, "done")
    assert len(seats(spelling)) == 1
