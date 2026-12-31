#!/usr/bin/env python3
"""Writes a build's own server, name, id and version into the project (see app-config.sh).

Run by the build scripts, not by hand: they put the changed files back afterwards.
"""
import os
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
env = {k: os.environ.get(k, "").strip() for k in (
    "HOPERNOVA_SERVER", "HOPERNOVA_PLAY_URL", "APP_NAME", "APP_ID", "APP_VERSION", "APP_VERSION_CODE", "APP_STRICT")}
OFFICIAL_ID = "com.zandaulion.hopernova"


def stop(why: str) -> None:
    sys.exit(f"app config: {why}")


def matches(key: str, pattern: str, example: str) -> None:
    if env[key] and not re.fullmatch(pattern, env[key]):
        stop(f"{key} is {env[key]!r}; it should look like {example}")


HOST = r"[A-Za-z0-9.-]+(:\d+)?"
matches("HOPERNOVA_SERVER", rf"wss?://{HOST}(/[\w./-]*)?", "wss://play.example.org/ws")
matches("HOPERNOVA_PLAY_URL", rf"https?://{HOST}(/[\w./-]*)?", "https://play.example.org/")
matches("APP_NAME", r"[^\"\\\n<>&]{1,30}", "Star Hoppers (up to 30 characters, no quotes)")
matches("APP_ID", r"[a-z][a-z0-9]*(\.[a-z][a-z0-9]*){1,5}", "org.example.starhoppers")
matches("APP_VERSION", r"\d+(\.\d+){1,2}", "1.0.0")
matches("APP_VERSION_CODE", r"[1-9]\d{0,8}", "12")
if env["APP_STRICT"]:
    for key in ("HOPERNOVA_SERVER", "APP_NAME", "APP_ID"):
        if not env[key]:
            stop(f"{key} is not set (docs/BUILD_APPS.md)")
    if env["APP_ID"] == OFFICIAL_ID:
        stop("APP_ID is the official app's; choose your own")


def rewrite(name: str, changes: list) -> None:
    path = root / name
    text = path.read_text(encoding="utf-8")
    for key, value in changes:
        text, n = re.subn(rf"^{re.escape(key)}=.*$", lambda _m: f"{key}={value}", text, flags=re.M)
        if n == 0:
            stop(f"{name} has no {key}")
    path.write_text(text, encoding="utf-8")


presets = []
if env["APP_NAME"]:
    rewrite("project.godot", [("config/name", f'"{env["APP_NAME"]}"')])
    presets.append(("package/name", f'"{env["APP_NAME"]}"'))
if env["APP_ID"]:
    presets += [("package/unique_name", f'"{env["APP_ID"]}"'), ("application/bundle_identifier", f'"{env["APP_ID"]}"')]
if env["APP_VERSION"]:
    presets += [("version/name", f'"{env["APP_VERSION"]}"'), ("application/short_version", f'"{env["APP_VERSION"]}"')]
if env["APP_VERSION_CODE"]:
    presets.append(("version/code", env["APP_VERSION_CODE"]))
rewrite("export_presets.cfg", presets)

server_file = root / "net_server.cfg"
server_file.unlink(missing_ok=True)
if env["HOPERNOVA_SERVER"]:
    server_file.write_text(env["HOPERNOVA_SERVER"] + "\n" + (env["HOPERNOVA_PLAY_URL"] + "\n" if env["HOPERNOVA_PLAY_URL"] else ""))
print(f"app config: {env['APP_NAME'] or 'official name'}, {env['APP_ID'] or 'official id'}, "
      f"server {env['HOPERNOVA_SERVER'] or 'none built in'}")
