"""Stands in for Claude Code in the trial: it speaks what desk asks of `claude`, and its idea of doing
a ticket is to run the ticket's text as a shell script."""

import json
import os
import re
import signal
import subprocess
import sys
import threading
import uuid

ACCOUNT = {
    "email": "worker@example.org",
    "subscriptionType": "max",
    "apiProvider": "firstParty",
}

ANSWERS = {
    "initialize": {
        "commands": [],
        "models": [],
        "agents": [],
        "account": ACCOUNT,
        "settings_applied": True,
    },
    "get_usage": {
        "subscription_type": "max",
        "rate_limits_available": True,
        "rate_limits": {"five_hour": {"utilization": 10, "resets_at": None}},
    },
    "get_context_usage": {"totalTokens": 1, "maxTokens": 100, "model": "claude"},
    "mcp_status": {"mcpServers": []},
}


def argument(name, default):
    given = [one.removeprefix(name + "=") for one in sys.argv if one.startswith(name + "=")]
    return given[0] if given else default


session = argument("--resume", str(uuid.uuid4()))
model = argument("--model", "claude")
writing = threading.Lock()
running = None
# An interrupt may come before the turn has begun to run anything.
is_stopped = threading.Event()


def write(message):
    with writing:
        print(json.dumps(message), flush=True)


def tell(kind, **fields):
    write({"type": kind, "session_id": session, "uuid": str(uuid.uuid4()), **fields})


def work(ticket):
    """One turn."""
    global running
    tell(
        "system",
        subtype="init",
        apiKeySource="none",
        model=model,
        permissionMode=argument("--permission-mode", "default"),
        slash_commands=[],
        mcp_servers=[],
        tools=[],
        cwd=os.getcwd(),
    )
    page = json.loads(subprocess.check_output(["kb", "show", ticket]))
    running = subprocess.Popen(
        ["bash", "-ec", page["body"]],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        start_new_session=True,
    )
    if is_stopped.is_set():
        os.killpg(running.pid, signal.SIGKILL)
    said, _ = running.communicate()
    running = None
    print(said, file=sys.stderr)
    text = {"type": "text", "text": said or "Done."}
    message = {
        "id": str(uuid.uuid4()),
        "type": "message",
        "role": "assistant",
        "model": model,
        "content": [text],
    }
    tell("assistant", message=message, parent_tool_use_id=None)
    tell(
        "result",
        subtype="success",
        is_error=False,
        result="",
        duration_ms=1,
        total_cost_usd=0,
        queued_turn_count=0,
    )


def main():
    if sys.argv[1:3] == ["auth", "status"]:
        print(json.dumps({"loggedIn": True, "authMethod": "claude.ai", **ACCOUNT}))
        return
    if not any("stream-json" in one for one in sys.argv):
        return
    ticket = None
    for line in sys.stdin:
        message = json.loads(line)
        if message["type"] == "control_request":
            asked = message["request"]["subtype"]
            if asked == "interrupt":
                is_stopped.set()
                if running:
                    os.killpg(running.pid, signal.SIGKILL)
            answer = {
                "subtype": "success",
                "request_id": message["request_id"],
                "response": ANSWERS.get(asked, {}),
            }
            write({"type": "control_response", "response": answer})
        elif message["type"] == "user" and not running:
            named = re.search(r"[Tt]icket (\d+)", json.dumps(message["message"]))
            ticket = named.group(1) if named else ticket
            is_stopped.clear()
            threading.Thread(target=work, args=[ticket]).start()


main()
