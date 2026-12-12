#!/usr/bin/env python3
"""Prints the newest Mihrab crash reports from the simulator host (CI), with the crashing thread."""
import glob
import json
import os
import sys

paths = sorted(glob.glob(os.path.expanduser("~/Library/Logs/DiagnosticReports/Mihrab*.ips")), key=os.path.getmtime, reverse=True)
if not paths:
    print("No Mihrab crash reports.")
    sys.exit(0)
for path in paths[:3]:
    print("---", path)
    text = open(path, encoding="utf-8", errors="replace").read()
    _, _, body = text.partition("\n")
    try:
        report = json.loads(body)
    except ValueError:
        print(text[:8000])
        continue
    ex, term = report.get("exception", {}), report.get("termination", {})
    print("EXCEPTION", ex.get("type"), ex.get("signal"), ex.get("subtype"), "|", term.get("indicator"), term.get("reasons"))
    if report.get("asi"):
        print("ASI", json.dumps(report["asi"], ensure_ascii=False)[:2000])
    images = report.get("usedImages", [])
    for thread in report.get("threads", []):
        if not thread.get("triggered"):
            continue
        print("THREAD", thread.get("name"), thread.get("queue"))
        for frame in thread.get("frames", [])[:45]:
            index = frame.get("imageIndex", 0)
            image = images[index].get("name", "?") if index < len(images) else "?"
            print("  ", image, frame.get("symbol", "?"), frame.get("sourceFile", ""), frame.get("sourceLine", ""))
