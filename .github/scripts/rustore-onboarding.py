"""Drive the signed APK with UI Automator on the disposable emulator only."""
import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path


def shell(*args):
    return subprocess.check_output(["adb", "shell", *map(str, args)], timeout=25).decode()


def screen(name):
    name = os.getenv("PHASE", "") + name
    time.sleep(2)
    shell("uiautomator", "dump", "/sdcard/window.xml")
    data = shell("cat", "/sdcard/window.xml")
    Path("phone", name + ".xml").write_text(data)
    Path("phone", name + ".png").write_bytes(
        subprocess.check_output(["adb", "exec-out", "screencap", "-p"], timeout=15)
    )
    return list(ET.fromstring(data).iter("node"))


def tap(node):
    x, y, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
    shell("input", "tap", (x + right) // 2, (y + bottom) // 2)


def choose(step, *texts):
    for attempt in range(5):
        nodes = screen(step + str(attempt))
        for node in nodes:
            if node.get("text", "").strip().casefold() in texts:
                x, y, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
                if right <= x or bottom - y < 16:
                    continue
                tap(node)
                return node.get("text").strip().casefold()
        shell("input", "swipe", 500, 1400, 500, 540, 450)
    raise RuntimeError("Missing onboarding step " + step)


choose("program", "техасский метод", "texas method")
choose("build", "построить программу", "build a program")
choose("schedule", "начать тренировки", "start training")
nodes = screen("after-schedule")
for node in nodes:
    if node.get("resource-id", "").endswith("permission_deny_button"):
        tap(node)
        break
nodes = screen("home")
assert any(n.get("package") == "com.texasprogram.app" for n in nodes)
assert not any("начать тренировки" in n.get("text", "").lower() for n in nodes)
print("Onboarding completed")

if os.getenv("PHASE") == "offline-":
    action = choose("start", "начать тренировку", "start workout", "тренироваться сегодня", "train today")
    if action in ("тренироваться сегодня", "train today"):
        choose("next", "ближайшая по плану", "next scheduled workout", "next planned workout")
    nodes = screen("active")
    assert any(n.get("text", "").strip().casefold() in ("finish", "завершить") for n in nodes)
    print("Workout opened offline")
