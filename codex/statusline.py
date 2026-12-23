"""Claude-style status line served over MCP stdio."""

from datetime import datetime
import json
import os
import subprocess
import sys

URI = "ui://dotfiles-statusline/footer"
STATE_KEY = "com.openai/codex-statusline-state"
WIDTH = 10
TRACK = "#444444"
DIM = "#808080"


def text(value, color):
    return {"type": "text", "props": {"color": color}, "children": [value]}


def row(children, gap=0, **props):
    return {"type": "row", "props": {"gap": gap, **props}, "children": children}


def usage(percent):
    rounded = round(percent)
    color = "#d75f5f" if rounded >= 85 else "#d7af5f" if rounded >= 60 else "#87d787"
    filled = max(0, min(WIDTH, (rounded * WIDTH + 50) // 100))
    return rounded, color, [color] * filled + [TRACK] * (WIDTH - filled)


def branch_at(cwd):
    try:
        return subprocess.run(
            ["git", "--no-optional-locks", "-C", cwd, "symbolic-ref", "--quiet", "--short", "HEAD"],
            capture_output=True, text=True, errors="replace", timeout=0.2,
        ).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def reset_label(epoch, label):
    if epoch is None:
        return []
    now = datetime.now().astimezone()
    reset = datetime.fromtimestamp(epoch).astimezone()
    days = (reset.date() - now.date()).days
    if label == "7d" and days:
        return [text(f"→{reset.day} {reset:%b}", DIM)] + ([f"({days}d)"] if days > 0 else [])

    minutes = max(0, (epoch - int(now.timestamp()) + 59) // 60)
    hours, minutes = divmod(minutes, 60)
    countdown = f"{hours}h {minutes:02d}m" if hours else f"{minutes}m"
    return [text(f"→{reset:%H:%M}", DIM)] + ([f"({countdown})"] if hours or minutes else [])


def render(state):
    thread = state.get("thread", {})
    model = thread.get("model", {})
    first = []
    if cwd := thread.get("workspace", {}).get("cwd"):
        first.append(text(os.path.basename(cwd.rstrip(os.sep)) or cwd, "blue"))
        if branch := branch_at(cwd):
            first.append(text(f"({branch})", "cyan"))
    first.append(text(model.get("display_name") or "Codex", "magenta"))
    if effort := model.get("reasoning_level"):
        first.append(text(effort, "#875f87"))
    percent = thread.get("usage", {}).get("context", {}).get("used_percentage")
    if percent is not None:
        rounded, color, cells = usage(percent)
        filled = cells.count(color)
        bar = [text("█" * count, shade) for count, shade in
               [(filled, color), (WIDTH - filled, TRACK)] if count]
        first.append(row([text("ctx:", color), row(bar), text(f"{rounded}%", color)], gap=1))

    snapshots = state.get("account", {}).get("rate_limits", [])
    snapshot = next((item for item in snapshots if item["limit_id"] == "codex"), {})
    windows = [window for window in
               (snapshot.get("primary_limit"), snapshot.get("secondary_limit")) if window]
    labels = []
    tracks = []
    for duration, label in [(300, "5h"), (10080, "7d")]:
        window = next((item for item in windows if item.get("window_minutes") == duration), None)
        if window is None:
            tracks.append([TRACK] * WIDTH)
            continue
        percent, color, cells = usage(window["used_percent"])
        tracks.append(cells)
        labels.append(row([text(label, DIM), text(f"{percent}%", color),
                           *reset_label(window.get("resets_at"), label)], gap=1))

    first_row = row(first, gap=1, wrap="wrap", rowGap=0)
    if not labels:
        return first_row
    bar = row([row([text("▀", top)], background=bottom) for top, bottom in zip(*tracks)])
    return {"type": "col", "props": {"gap": 0},
            "children": [first_row, row([bar, *labels], gap=1, wrap="wrap", rowGap=0)]}


def respond(method, params):
    if method == "initialize":
        return {"protocolVersion": "2025-06-18", "capabilities": {"tools": {}, "resources": {}},
                "serverInfo": {"name": "dotfiles-statusline", "version": "1.0"}}
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [{
            "name": "statusline", "title": "Claude-style status line",
            "inputSchema": {"type": "object", "properties": {}},
            "_meta": {"openai/ui": {"entrypoints": [{"type": "statusline", "resourceUri": URI}]}},
        }]}
    if method == "resources/list":
        return {"resources": [{"uri": URI, "name": "footer", "mimeType": "application/json"}]}
    if method == "resources/templates/list":
        return {"resourceTemplates": []}
    if method == "resources/read" and params.get("uri") == URI:
        state = params.get("_meta", {}).get(STATE_KEY, {})
        return {"contents": [{"uri": URI, "mimeType": "application/json",
                              "text": json.dumps(render(state))}]}
    raise KeyError(method)


def main():
    for line in sys.stdin.buffer:
        reply = {"jsonrpc": "2.0", "id": None}
        try:
            request = json.loads(line)
            if not isinstance(request, dict) or not isinstance(request.get("method"), str):
                reply["error"] = {"code": -32600, "message": "Invalid request"}
            elif "id" not in request:
                continue
            else:
                reply["id"] = request["id"]
                reply["result"] = respond(request["method"], request.get("params", {}))
        except json.JSONDecodeError:
            reply["error"] = {"code": -32700, "message": "Parse error"}
        except KeyError:
            reply["error"] = {"code": -32601, "message": "Unknown method or resource"}
        except (TypeError, ValueError, AttributeError, OverflowError, OSError):
            reply["error"] = {"code": -32602, "message": "Invalid parameters"}
        print(json.dumps(reply), flush=True)


if __name__ == "__main__":
    main()
