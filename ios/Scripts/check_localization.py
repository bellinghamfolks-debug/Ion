#!/usr/bin/env python3
"""Fails the build when a localization key used in Swift is missing from ar or en.

Usage: check_localization.py <ios-dir>   (runs as an Xcode pre-build script)
       check_localization.py <ios-dir> --list   (prints every key found, for maintenance)

Keys are dotted identifiers in string literals (e.g. "home.nextPrayer"). Literals on lines
that are clearly storage keys (UserDefaults, AppStorage, Keychain) are skipped. Keys built at
runtime (e.g. "prayer.\\(name)") are expanded from DYNAMIC below.
"""
import os
import re
import sys

KEY = re.compile(r'"([a-z][A-Za-z0-9]*(?:\.[A-Za-z0-9]+)+)"')
STORAGE_HINTS = ("forKey", "@AppStorage", "UserDefaults", "KeychainStore", "Key = \"", "Key: String = \"",
                 "static let optInKey", "subsystem:", "identifier:", "bundleIdentifier", "kind: \"", "pathExtension",
                 "forResource", "appendingPathComponent", "withExtension", "Logger(", "TaskID", "BGAppRefresh",
                 "registerFonts", "\".refresh\"", "UTType", "MihrabApp", "contentsOf", "public static let")
SYMBOL_CONTEXT = re.compile(r'(systemName|systemImage|systemImageName|symbol)\s*:\s*[^,]*$')
NAMESPACES = {"adhkar", "announcements", "asr", "assistant", "audio", "calendar", "common", "compass", "content",
              "error", "fast", "help", "highLat", "home", "insights", "intent", "khatma", "location", "method", "more",
              "notif", "notifications", "numerals", "occasion", "onboarding", "prayer", "privacy", "qibla", "quick",
              "quran", "ramadan", "settings", "sound", "source", "sources", "stats", "status", "tab", "tasbeeh",
              "theme", "tracker", "trackers", "update", "voluntary", "watch", "widget", "worship", "zakat", "app", "dhikr", "misbaha", "kaaba", "reader", "qiblax", "alarms",
              "ramadanAlarm", "guide", "hajj", "travel", "voice", "day", "recite", "hifz", "meaning", "ask", "scan", "hadithCheck", "groups",
              "kids", "simple", "smart", "offline"}
FILE_LIKE = re.compile(r'\.(json|sqlite|wav|caf|mp3|ttf|otf|plist|png|txt|csv|strings)$')

DYNAMIC = {
    "prayer": ["fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha"],
    "status": ["onTime", "late", "missed", "madeUp"],
    "voluntary": ["rawatib", "duha", "witr", "tahajjud", "taraweeh"],
    "fast": ["ramadan", "voluntary", "makeUp", "vow"],
    "theme": ["system", "light", "dark"],
    "numerals": ["automatic", "western", "arabicIndic"],
    "compass": ["N", "E", "S", "W"],
    "occasion": ["islamicNewYear", "tasua", "ashura", "ramadanStart", "lastTenNights", "eidAlFitr", "shawwalFasting",
                 "firstTenDhulHijjah", "dayOfTarwiyah", "dayOfArafah", "eidAlAdha", "daysOfTashreeq", "whiteDays"],
    "method": ["ummAlQura", "muslimWorldLeague", "isna", "egyptian", "karachi", "dubai", "kuwait", "qatar",
               "singapore", "turkey", "tehran", "france", "custom"],
    "asr": ["standard", "hanafi"],
    "ramadanAlarm": ["suhoor", "imsak", "iftar", "imsak.title", "iftar.title"],
    "highLat": ["none", "middleOfNight", "seventhOfNight", "twilightAngle"],
}


def strings_keys(path):
    keys = set()
    if not os.path.exists(path):
        return keys
    with open(path, encoding="utf-8") as f:
        for m in re.finditer(r'^\s*"((?:[^"\\]|\\.)+)"\s*=', f.read(), re.M):
            keys.add(m.group(1))
    return keys


def used_keys(root):
    found = {}
    for base in ("Mihrab", "MihrabWidgets", "MihrabWatch", "MihrabWatchWidgets", "Shared"):
        for dirpath, _, files in os.walk(os.path.join(root, base)):
            for name in files:
                if not name.endswith(".swift"):
                    continue
                path = os.path.join(dirpath, name)
                with open(path, encoding="utf-8") as f:
                    for n, line in enumerate(f, 1):
                        if "l10n-ignore" in line or any(h in line for h in STORAGE_HINTS):
                            continue
                        for m in KEY.finditer(line):
                            k = m.group(1)
                            if k.split(".")[0] not in NAMESPACES or FILE_LIKE.search(k):
                                continue
                            if SYMBOL_CONTEXT.search(line[:m.start()]):
                                continue
                            found.setdefault(k, f"{os.path.relpath(path, root)}:{n}")
    for prefix, names in DYNAMIC.items():
        for n in names:
            found.setdefault(f"{prefix}.{n}", "dynamic")
    return found


def json_title_keys(root):
    """titleKey values in the bundled content JSON (shown with L10n.t)."""
    import json
    keys = set()
    content = os.path.join(root, "Mihrab", "Resources", "Content")
    for name in ("adhkar.json", "duas.json"):
        path = os.path.join(content, name)
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                for c in json.load(f).get("categories", []):
                    keys.add(c.get("titleKey", ""))
    return {k for k in keys if k}


def named_in_texts(path):
    """Names of buttons and pages that a text takes from other texts, written {key} (HelpView.fill)."""
    with open(path, encoding="utf-8") as f:
        return {(m.group(1), k) for m in re.finditer(r'^"([^"]+)" = "(.*)";$', f.read(), re.M)
                for k in re.findall(r"\{([a-z][A-Za-z0-9.]*)\}", m.group(2))}


def unused(root, have, used):
    """Texts no screen shows any more: they go stale unseen, so they are removed instead."""
    src = ""
    for folder, _, files in os.walk(root):
        for name in files:
            if name.endswith(".swift"):
                with open(os.path.join(folder, name), encoding="utf-8") as f:
                    src += f.read()
    built = tuple(set(re.findall(r'"([a-zA-Z]+(?:\.[A-Za-z]+)*\.)\\\(', src)))
    return sorted(k for k in have if k not in used and f'"{k}"' not in src and not k.startswith(built))


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    used = used_keys(root)
    for k in json_title_keys(root):
        used.setdefault(k, "Mihrab/Resources/Content (titleKey)")
    if "--list" in sys.argv:
        for k in sorted(used):
            print(k)
        return 0
    failed = False
    for lang in ("ar", "en"):
        have = strings_keys(os.path.join(root, "Mihrab", "Resources", f"{lang}.lproj", "Localizable.strings"))
        missing = sorted(k for k in used if k not in have)
        for k in missing:
            print(f"error: missing {lang} localization for \"{k}\" (first used at {used[k]})")
        failed |= bool(missing)
    folder = os.path.join(root, "Mihrab", "Resources")
    for lang in ("ar", "en", "ur", "id", "tr", "bn", "fa"):
        path = os.path.join(folder, f"{lang}.lproj", "Localizable.strings")
        have = strings_keys(path)
        for source, k in sorted(named_in_texts(path)):
            if k not in have:
                print(f"error: {lang} text \"{source}\" names \"{k}\", which does not exist")
                failed = True
    for k in unused(root, strings_keys(os.path.join(folder, "ar.lproj", "Localizable.strings")), used):
        print(f"error: no screen uses the text \"{k}\" any more; remove it from Scripts/l10n")
        failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
