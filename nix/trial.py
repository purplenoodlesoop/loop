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
    """The tabs that the ticket got, in their order."""
    journal = machine.succeed("journalctl -u loop -o cat")
    return re.findall(rf"#{number} (\w+) in (\S+)", journal)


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
