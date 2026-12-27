#!/usr/bin/env python3
"""Real screenshots for the benchmark: each snippet of a rendered set, opened in a real editor on this Mac, captured as
that window alone and cropped to the editor area, the way a Squint user selects code. Writes a set folder with images/,
truth/ and manifest.json that run.py and score.py read like any other set.

    python3 bench/capture_real.py <rendered set> <output set> <setup> [<setup> ...]
    python3 bench/capture_real.py bench/data-dev bench/data-real-dev dark-modern light-modern

The editor is VS Code, started as its own instance with throwaway settings, so the user's VS Code is never touched.
Snippets take the given setups in turn. Needs Screen Recording permission for the terminal or app running this.
Images contain the benchmark's code, so they stay out of git like the rendered ones.
"""
import json
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

CODE = "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
WORK = Path(tempfile.gettempdir()) / "squint-real-capture"
# One editor setup is one "source": a set never shares a setup with another set.
SETUPS = {
    "dark-modern": {"theme": "Default Dark Modern", "font": "Menlo", "size": 12, "line_numbers": True},
    "light-modern": {"theme": "Default Light Modern", "font": "Monaco", "size": 14, "line_numbers": True},
    "solarized-dark": {"theme": "Solarized Dark", "font": "Menlo", "size": 15, "line_numbers": True},
    "quiet-light": {"theme": "Quiet Light", "font": "Courier New", "size": 14, "line_numbers": False},
    "monokai": {"theme": "Monokai", "font": "Andale Mono", "size": 16, "line_numbers": True},
    "light-plus": {"theme": "Default Light+", "font": "Monaco", "size": 13, "line_numbers": False},
}
# The selection, in points: from the window's left edge and just below its title bar, to a little past the snippet's
# longest line and last line, like a loose drag over the code. Monospaced characters are about 0.6 of the font size
# wide and VS Code's lines 1.5 times its size tall on a Mac; the margins absorb the difference.
TITLE_BAR, GUTTER, MARGIN = 31, 80, 60
SETTLE = 1.5  # seconds for the editor to finish drawing after the window shows the file


def settings(setup):
    return {
        "workbench.colorTheme": setup["theme"], "editor.fontFamily": setup["font"], "editor.fontSize": setup["size"],
        "editor.lineNumbers": "on" if setup["line_numbers"] else "off",
        # Only the editor: no minimap, tabs, breadcrumbs, side bars, banners or prompts.
        "editor.minimap.enabled": False, "workbench.editor.showTabs": "none", "breadcrumbs.enabled": False,
        "workbench.activityBar.location": "hidden", "workbench.statusBar.visible": False,
        "workbench.sideBar.location": "left", "workbench.secondarySideBar.defaultVisibility": "hidden",
        "chat.disableAIFeatures": True, "chat.commandCenter.enabled": False, "window.commandCenter": False,
        "workbench.startupEditor": "none", "window.restoreWindows": "none", "window.newWindowDimensions": "maximized",
        "workbench.editor.limit.enabled": True, "workbench.editor.limit.value": 1,
        "security.workspace.trust.enabled": False, "extensions.ignoreRecommendations": True,
        "workbench.tips.enabled": False, "update.mode": "none", "telemetry.telemetryLevel": "off",
        "editor.wordWrap": "off", "files.autoSave": "off",
    }


def windows():
    helper = WORK / "window-list"
    if not helper.exists():
        subprocess.run(["swiftc", "-O", Path(__file__).with_name("WindowList.swift"), "-o", helper], check=True)
    rows = subprocess.check_output([helper], text=True).splitlines()
    return [row.split("\t") for row in rows]


def window_showing(name, timeout=20):
    deadline = time.time() + timeout
    while time.time() < deadline:
        for wid, owner, title in windows():
            if owner == "Code" and title.startswith(name):
                return wid
        time.sleep(0.3)
    raise TimeoutError(f"no VS Code window showing {name}")


def capture(wid, out, scale, text, font_size):
    full = WORK / "window.png"
    subprocess.run(["screencapture", "-x", "-o", "-l", wid, full], check=True)
    size = subprocess.check_output(["sips", "-g", "pixelWidth", "-g", "pixelHeight", full], text=True).split()
    width, height = int(size[size.index("pixelWidth:") + 1]), int(size[size.index("pixelHeight:") + 1])
    lines = text.rstrip("\n").split("\n")
    right = GUTTER + max(map(len, lines)) * font_size * 0.62 + MARGIN
    bottom = TITLE_BAR + (len(lines) + 1) * font_size * 1.6 + MARGIN / 2
    left, top = 0, TITLE_BAR * scale
    crop_w, crop_h = min(width, int(right * scale)), min(height, int(bottom * scale)) - top
    subprocess.run(["sips", "-c", str(crop_h), str(crop_w), "--cropOffset", str(top), str(left), full, "--out", out],
                   check=True, capture_output=True)


def main():
    source, target, setup_names = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
    assert all(name in SETUPS for name in setup_names), f"setups: {', '.join(SETUPS)}"
    rendered = json.loads((source / "manifest.json").read_text())
    for sub in ("images", "truth"):
        (target / sub).mkdir(parents=True, exist_ok=True)
    files, user = WORK / "files", WORK / "user"
    (user / "User").mkdir(parents=True, exist_ok=True)
    files.mkdir(parents=True, exist_ok=True)
    scale = 2  # Retina

    manifest, current = [], None
    for index, item in enumerate(rendered):
        name = setup_names[index % len(setup_names)]
        if name != current:
            (user / "User" / "settings.json").write_text(json.dumps(settings(SETUPS[name]), indent=2))
            current = name
            time.sleep(2)  # VS Code applies changed settings live
        extension = "py" if item["language"] == "python" else "js"
        snippet = files / f"{item['id']}-{name}.{extension}"
        truth = (source / "truth" / f"{item['id']}.txt").read_text()
        snippet.write_text(truth)
        subprocess.run([CODE, "--user-data-dir", user, "--extensions-dir", WORK / "extensions", "-r", snippet],
                       check=True, capture_output=True)
        wid = window_showing(snippet.name)
        time.sleep(SETTLE)
        capture(wid, target / "images" / f"{item['id']}.png", scale, truth, SETUPS[name]["size"])
        shutil.copy(source / "truth" / f"{item['id']}.txt", target / "truth" / f"{item['id']}.txt")
        setup = SETUPS[name]
        manifest.append({"id": item["id"], "language": item["language"], "source": name, "condition": "real-vscode",
                         "theme": setup["theme"], "font": setup["font"], "size": setup["size"],
                         "line_numbers": setup["line_numbers"], "rendered_from": source.name})
        print(f"{item['id']}: {name}", flush=True)
    (target / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"{len(manifest)} real captures -> {target}")


if __name__ == "__main__":
    main()
