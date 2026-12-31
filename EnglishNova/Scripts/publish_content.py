#!/usr/bin/env python3
"""Publishes the content of this folder to phones that already have the app.

  publish_content.py --minimum 3.2.0 --notes "ما الجديد" [--dry-run]

--minimum is the oldest app that can read this content: raise it when a file gains something
older apps cannot decode. The server answers only the developer: the token comes from
BASIR_CLIENT_TOKEN when it is set, or from the connection itself, and is never printed.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

import content_version

SERVER = "https://basir-convert-api-1045442243599.europe-west4.run.app/api/englishnova/"
CHECKS = ["audit_curriculum_quality.py", "audit_lesson_guides.py", "audit_library.py", "test_curriculum_review.py", "validate_project.py"]


def call(path: str, data: bytes | None = None, kind: str = "application/json", encoding: str | None = None) -> tuple[int, bytes]:
    request = urllib.request.Request(path if path.startswith("https:") else SERVER + path, data=data, headers={"Content-Type": kind})
    if os.environ.get("BASIR_CLIENT_TOKEN"):
        request.add_header("X-Basir-Client-Token", os.environ["BASIR_CLIENT_TOKEN"])
    try:
        with urllib.request.urlopen(request, timeout=120) as answer:
            return answer.status, answer.read()
    except urllib.error.HTTPError as error:
        return error.code, error.read()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--minimum", required=True)
    parser.add_argument("--notes", required=True)
    parser.add_argument("--dry-run", action="store_true")
    options = parser.parse_args()

    here = Path(__file__).resolve().parent
    running = [(name, subprocess.Popen([sys.executable, str(here / name)], cwd=here.parent, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)) for name in CHECKS]
    failed = [name for name, check in running if (check.communicate(), check.returncode)[1] != 0]
    if failed or content_version.problem():
        raise SystemExit(f"not published: {failed or content_version.problem()}")

    version, content = content_version.record()["version"], content_version.files()
    status, body = call("v1/content/pack")
    current = json.loads(body) if status == 200 else {"version": 0, "files": []}
    if status not in (200, 404):
        raise SystemExit(f"the server answered {status}")
    known = {item["name"]: item["sha256"] for item in current["files"]}
    shas = {name: hashlib.sha256(data).hexdigest() for name, data in content.items()}
    changed = [name for name in content if known.get(name) != shas[name]]
    print(f"published now: {current['version']}, here: {version}, changed files: {', '.join(changed) or 'none'}")
    if version <= current["version"]:
        raise SystemExit("nothing to publish: this version is already out")
    if options.dry_run:
        return
    for name in changed:
        status, body = call(f"dev/content/file/{name}", content[name], "application/octet-stream")
        if status != 200 or json.loads(body)["sha256"] != shas[name]:
            raise SystemExit(f"{name} was not uploaded: {status} {body[:200]!r}")
        print("uploaded", name)
    status, body = call("dev/content/pack", json.dumps({"version": version, "minimumAppVersion": options.minimum,
                                                        "notesAr": options.notes, "files": shas}).encode())
    if status != 200:
        raise SystemExit(f"not published: {status} {body[:200]!r}")
    # What a phone will get.
    status, body = call("v1/content/pack")
    for item in json.loads(body)["files"]:
        status, data = call(item["url"])
        if status != 200 or hashlib.sha256(data).hexdigest() != shas[item["name"]]:
            raise SystemExit(f"{item['name']} is served wrong: {status}")
    print("published", version, "and every file checked")


if __name__ == "__main__":
    main()
