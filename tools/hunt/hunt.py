#!/usr/bin/env python3 -I
"""ENG-T18, N13: sets up and checks the weekly recipe hunt on Anthropic's service (Claude Managed Agents).

  tools/hunt/hunt.py create        make the environment, agent and deployment once; the deployment starts PAUSED
  tools/hunt/hunt.py update        send changed instructions, sites or budget to the agent and the deployment
  tools/hunt/hunt.py status        show the deployment's state and next runs
  tools/hunt/hunt.py run           ONE REAL HUNT. IT COSTS MONEY: needs the owner's yes in Private/hunt/yes.
                                   The phone shows its ideas at the next open, on any day
  tools/hunt/hunt.py result        show the newest run: state, cost, searches, ideas

create, update, status and result cost nothing. The key is CLAUDE_DEV_API_KEY in Config/Local.xcconfig (the EZFeed
workspace); it is never printed. The IDs go to Private/hunt/ids.json, and the deployment's ID to Config/Local.xcconfig
(HUNT_DEPLOYMENT_ID), where the app reads it. A run's yes: echo "cap 1.00" > Private/hunt/yes  (used once; the run's
budget is half the cap).
"""
import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
PRIVATE = ROOT / "Private/hunt"
IDS = PRIVATE / "ids.json"
XCCONFIG = ROOT / "Config/Local.xcconfig"
API = "https://api.anthropic.com/v1"

# Each weekly run's hard stop, in US cents (a run may end one request past it).
BUDGET_CENTS = 50
# Sunday 16:00 UK time: before the Sunday 18:00 plan, and far from the 1 to 3 AM clock change.
SCHEDULE = {"type": "cron", "expression": "0 16 * * 0", "timezone": "Europe/London"}


def stop(line):
    sys.exit(line)


def setting(name):
    match = re.search(rf"^\s*{name}\s*=\s*(\S+)", XCCONFIG.read_text(), re.M) if XCCONFIG.exists() else None
    return match.group(1) if match else None


def call(method, path, body=None):
    key = setting("CLAUDE_DEV_API_KEY")
    if not key:
        stop("HUNT_NO_KEY: CLAUDE_DEV_API_KEY is not in Config/Local.xcconfig.")
    request = urllib.request.Request(
        API + path, method=method, data=None if body is None else json.dumps(body).encode(),
        headers={"x-api-key": key, "anthropic-version": "2026-10-21",
                 "anthropic-beta": "managed-agents-2026-04-01", "content-type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        stop(f"HUNT_API: {method} {path} gave {error.code}: {error.read().decode(errors='replace')[:600]}")


def ids():
    return json.loads(IDS.read_text()) if IDS.exists() else {}


def save(found):
    PRIVATE.mkdir(parents=True, exist_ok=True)
    IDS.write_text(json.dumps(found, indent=2) + "\n")


def sites():
    """OQ7: the one list, in EZFeedCore/Sources/EZFeedAI/Hunt.swift."""
    source = (ROOT / "EZFeedCore/Sources/EZFeedAI/Hunt.swift").read_text()
    found = re.findall(r'"([a-z0-9.-]+)"', re.search(r"static let sites = \[(.*?)\]", source, re.S).group(1))
    return found or stop("HUNT_NO_SITES: no sites in Hunt.swift.")


def model():
    """Model IDs live only in App/AI/AIModels.swift: `careful` does the hunt (N11)."""
    name = re.search(r"careful: ClaudeModel = \.(\w+)", (ROOT / "App/AI/AIModels.swift").read_text()).group(1)
    family, major, minor = re.fullmatch(r"([a-z]+)(\d+)(?:_(\d+))?", name).groups()
    return "-".join(part for part in ("claude", family, major, minor) if part)


def agent():
    web = {"enabled": True, "permission_policy": {"type": "always_allow"}, "allowed_domains": sites()}
    return {
        "name": "EZFeed weekly recipe hunt",
        "model": {"id": model(), "effort": "medium"},
        "system": (ROOT / "tools/hunt/prompt.txt").read_text(),
        "tools": [
            # Only web search and page reading. No shell, no files.
            {"type": "agent_toolset_20260401",
             "default_config": {"enabled": False, "permission_policy": {"type": "always_allow"}},
             "configs": [
                 {"name": "web_search", **web,
                  "user_location": {"type": "approximate", "country": "GB", "timezone": "Europe/London"}},
                 {"name": "web_fetch", **web, "max_content_tokens": 5000},
             ]},
            {"type": "custom", "name": "save_ideas",
             "description": "Saves this week's recipe ideas, the easiest first. Call it once, at the end.",
             "input_schema": {
                 "type": "object", "required": ["ideas"],
                 "properties": {"ideas": {"type": "array", "items": {
                     "type": "object", "required": ["main", "link", "name", "reason"],
                     "properties": {"main": {"type": "array", "items": {"type": "string"},
                                             "description": "The main ingredients, at most 8."},
                                    "link": {"type": "string", "description": "The recipe page's link."},
                                    "name": {"type": "string", "description": "The dish, at most 8 words."},
                                    "reason": {"type": "string",
                                               "description": "Why it is easy, at most 5 words."}}}}}}},
        ],
    }


def networking():
    return {"type": "cloud", "networking": {
        "type": "limited", "allow_package_managers": False, "allow_mcp_servers": False,
        "allowed_hosts": [host for site in sites() for host in (site, "*." + site)]}}


def deployment(cents=BUDGET_CENTS):
    return {"name": "EZFeed weekly recipe hunt", "schedule": SCHEDULE,
            "budget": {"type": "limit", "max_list_cost": {"amount": str(cents), "currency": "USD"}}}


def message():
    # Made-up food rules, only until the phone sends the owner's own (App/Hunt/).
    text = (ROOT / "tools/hunt/example-message.txt").read_text().strip()
    return [{"type": "user.message", "content": [{"type": "text", "text": text}]}]


def create():
    found = ids()
    if "environment" not in found:
        found["environment"] = call("POST", "/environments",
                                    {"name": "EZFeed recipe sites", "config": networking()})["id"]
        save(found)
    if "agent" not in found:
        found["agent"] = call("POST", "/agents", agent())["id"]
        save(found)
    if "deployment" not in found:
        made = call("POST", "/deployments", {**deployment(), "agent": found["agent"],
                                             "environment_id": found["environment"], "initial_events": message()})
        found["deployment"] = made["id"]
        save(found)
        # Nothing is spent each week until the owner turns the hunt on in the app.
        call("POST", f"/deployments/{made['id']}/pause", {})
    if not setting("HUNT_DEPLOYMENT_ID"):
        with XCCONFIG.open("a") as file:
            file.write(f"\n// The weekly recipe hunt (tools/hunt/hunt.py create).\nHUNT_DEPLOYMENT_ID = {found['deployment']}\n")
    status()


def update():
    found = ids() or stop("HUNT_NOT_MADE: run tools/hunt/hunt.py create first.")
    call("POST", f"/environments/{found['environment']}", {"config": networking()})
    now = call("GET", f"/agents/{found['agent']}")
    call("POST", f"/agents/{found['agent']}", {**agent(), "version": now["version"]})
    # The same agent ID moves the deployment to the agent's newest version.
    call("POST", f"/deployments/{found['deployment']}", {**deployment(), "agent": found["agent"]})
    status()


def status():
    found = ids() or stop("HUNT_NOT_MADE: run tools/hunt/hunt.py create first.")
    made = call("GET", f"/deployments/{found['deployment']}")
    print(f"hunt: {made['status']}, agent version {made['agent'].get('version')}, "
          f"budget {made['budget']['max_list_cost']['amount']} cents a run, model {model()}")
    print("hunt: next runs", ", ".join(made["schedule"].get("upcoming_runs_at", [])[:3]) or "none (paused)")


def run():
    found = ids() or stop("HUNT_NOT_MADE: run tools/hunt/hunt.py create first.")
    yes = PRIVATE / "yes"
    cap = re.fullmatch(r"cap (\d+(?:\.\d+)?)", yes.read_text().strip()) if yes.exists() else None
    if not cap:
        stop('HUNT_NEEDS_YES: a run costs money. fix: ask the owner, then: echo "cap 1.00" > Private/hunt/yes')
    # A run can end one request past its budget, so the budget is half the owner's cap.
    cents = min(int(float(cap.group(1)) * 50), BUDGET_CENTS)
    used = PRIVATE / "used"
    used.mkdir(exist_ok=True)
    yes.rename(used / f"yes-{int(time.time())}")
    call("POST", f"/deployments/{found['deployment']}", deployment(cents))
    try:
        made = call("POST", f"/deployments/{found['deployment']}/run", {})
        if not made.get("session_id"):
            stop(f"HUNT_RUN_FAILED: {made.get('error')}")
        print(f"hunt: started, budget {cents} cents", flush=True)
        for _ in range(60):
            time.sleep(10)
            if call("GET", f"/sessions/{made['session_id']}")["status"] in ("idle", "terminated"):
                break
        else:
            print("hunt: still working after 10 minutes")
    finally:
        # Sunday's hunt keeps its own budget.
        call("POST", f"/deployments/{found['deployment']}", deployment())
    result()


def result():
    found = ids() or stop("HUNT_NOT_MADE: run tools/hunt/hunt.py create first.")
    runs = call("GET", f"/deployment_runs?deployment_id={found['deployment']}&limit=5")["data"]
    if not runs:
        stop("hunt: no runs yet")
    newest = max(runs, key=lambda one: one["created_at"])
    if not newest.get("session_id"):
        stop(f"hunt: the run failed: {newest.get('error')}")
    session = call("GET", f"/sessions/{newest['session_id']}")
    events, page = [], None
    while True:
        part = call("GET", f"/sessions/{newest['session_id']}/events?limit=100" + (f"&page={page}" if page else ""))
        events += part["data"]
        page = part.get("next_page")
        if not page:
            break
    # N10: the run starts with the owner's food rules, sent by the phone. They are not kept on this Mac.
    events = [event for event in events if event["type"] != "user.message"]
    session = {"status": session["status"], "usage": session.get("usage")}
    results = PRIVATE / "results"
    results.mkdir(parents=True, exist_ok=True)
    (results / f"{newest['session_id']}.json").write_text(
        json.dumps({"run": newest, "session": session, "events": events}, indent=1))
    print(f"hunt: {session['status']}, usage {json.dumps(session.get('usage'))}")
    for event in events:
        if event["type"] == "agent.tool_use":
            print(f"  {event.get('name')}: {json.dumps(event.get('input'))[:160]}")
        elif event["type"] == "session.status_idle":
            print(f"  idle: {event.get('stop_reason')}")
        elif event["type"] == "session.error":
            print(f"  error: {json.dumps(event)[:300]}")
        elif event["type"] == "agent.custom_tool_use":
            for idea in event["input"].get("ideas", []):
                print(f"  idea: {idea.get('name')} | {idea.get('reason')} | {idea.get('link')}")
                print(f"        main: {', '.join(idea.get('main') or [])}")


if __name__ == "__main__":
    jobs = {"create": create, "update": update, "status": status, "run": run, "result": result}
    if len(sys.argv) != 2 or sys.argv[1] not in jobs:
        stop(__doc__)
    jobs[sys.argv[1]]()
