"""Install portable Codex defaults and the local status-line provider."""

from datetime import datetime
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile
import tomllib

home = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
config = (home / "config.toml").resolve()
original = config.read_text() if config.exists() else ""
expected = tomllib.loads(original)
updated = original
source = Path(__file__).resolve().parent
defaults = tomllib.loads((source / "config.toml").read_text())
managed = {"tui_extensions_statusline", "status_line", "status_line_use_colors", "status_line_provider"}
root = {key: value for key, value in defaults.items() if not isinstance(value, dict)}
sections = [
    ("", root, expected),
    ("features", defaults["features"], expected.setdefault("features", {})),
    ("tui", defaults["tui"], expected.setdefault("tui", {})),
    ("mcp_servers.dotfiles-statusline", {
        "command": sys.executable,
        "args": [str(source / "statusline.py")],
    }, expected.setdefault("mcp_servers", {}).setdefault("dotfiles-statusline", {})),
]


def toml_value(value):
    if isinstance(value, dict):
        fields = (f"{key} = {toml_value(item)}" for key, item in value.items())
        return "{ " + ", ".join(fields) + " }"
    return json.dumps(value, ensure_ascii=False)


for section, settings, table in sections:
    body_start = 0
    if section:
        header = re.search(r"(?m)^[ \t]*\[" + re.escape(section) + r"\][ \t]*(?:#[^\n]*)?$", updated)
        if not header:
            updated = updated.rstrip() + f"\n\n[{section}]\n"
            body_start = len(updated)
        else:
            body_start = header.end() + 1
            if body_start > len(updated):
                updated += "\n"
    next_header = re.search(r"(?m)^[ \t]*\[", updated[body_start:])
    body_end = body_start + next_header.start() if next_header else len(updated)
    body = updated[body_start:body_end]
    for key, value in reversed(list(settings.items())):
        if table.get(key) == value:
            continue
        if key in table and key not in managed and section != "mcp_servers.dotfiles-statusline":
            continue
        assignment = f"{key} = {toml_value(value)}"
        if key in table:
            pattern = r"(?m)^[ \t]*" + re.escape(key) + r"[ \t]*="
            if isinstance(value, list) and isinstance(table[key], list):
                # Skip quoted strings and comments when looking for the array's closing bracket.
                pattern += r"""\s*\[(?:"(?:[^"\\]|\\.)*"|'[^']*'|\#[^\n]*|[^\]"'\#])*\]"""
            else:
                pattern += r".*$"
            body, count = re.subn(pattern, lambda _: assignment, body)
            if count != 1:
                sys.exit(f"Could not update {section}.{key} in {config}")
        else:
            body = assignment + "\n" + body
        table[key] = value
    updated = updated[:body_start] + body + updated[body_end:]

if tomllib.loads(updated) != expected:
    sys.exit(f"Could not safely update {config}")
if updated != original:
    config.parent.mkdir(parents=True, exist_ok=True)
    if config.exists():
        backup = config.with_name(f"{config.name}.bak.{datetime.now():%Y%m%d%H%M%S%f}")
        shutil.copy2(config, backup)
        print(f"Backed up {config} to {backup}")
    with tempfile.NamedTemporaryFile(mode="w", dir=config.parent, delete=False) as temp:
        temp.write(updated.lstrip("\n"))
    try:
        os.replace(temp.name, config)
    finally:
        Path(temp.name).unlink(missing_ok=True)
print(f"Codex config installed in {config}")
