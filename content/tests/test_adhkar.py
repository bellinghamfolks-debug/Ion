"""The adhkar and duas files: built from the reviewed source, and every entry readable by the app."""
import json
import pathlib
import re
import subprocess
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
CONTENT = ROOT / "ios" / "Mihrab" / "Resources" / "Content"
sys.path.insert(0, str(ROOT / "content" / "data"))
import build_adhkar  # noqa: E402

COUNT_IN_TEXT = re.compile(r"\(\s*(ثلاث|سبع|عشر|مائة|أربع|مرة)")
INSTRUCTION_IN_TEXT = re.compile(r"(^|\s)(من قال|إذا عطس|كان النبي|كان رسول الله|قال رسول الله|ثم ليسلم|ويتفل|يقول:)")


class AdhkarFilesTests(unittest.TestCase):
    def test_files_are_up_to_date(self):
        result = subprocess.run([sys.executable, str(ROOT / "content/data/build_adhkar.py"), "--check"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def items(self):
        for name in ("adhkar.json", "duas.json"):
            data = json.loads((CONTENT / name).read_text(encoding="utf-8"))
            self.assertEqual(data["version"], 3, name)
            for category in data["categories"]:
                self.assertTrue(category["items"], category["id"])
                yield from category["items"]

    def test_only_the_words_are_in_the_text(self):
        for item in self.items():
            text = item.get("text", "")
            self.assertFalse(COUNT_IN_TEXT.search(text), f"{item['id']}: a count is in the text")
            self.assertFalse(INSTRUCTION_IN_TEXT.search(build_adhkar.strip(text)), f"{item['id']}: an instruction is in the text")

    def test_every_item_has_a_source_meaning_and_valid_shape(self):
        ids = set()
        for item in self.items():
            self.assertNotIn(item["id"], ids)
            ids.add(item["id"])
            self.assertTrue(item["source"], item["id"])
            self.assertTrue(item["meaning_en"], item["id"])
            self.assertGreater(item["repeat"], 0)
            if item["type"] == "quran":
                self.assertLessEqual(item["quran"]["from"], item["quran"]["to"])
            else:
                self.assertTrue(item.get("text"), item["id"])
            for part in item.get("parts", []):
                self.assertTrue(("text" in part) != ("quran" in part), item["id"])

    def test_morning_and_evening_follow_the_book(self):
        data = json.loads((CONTENT / "adhkar.json").read_text(encoding="utf-8"))
        cats = {c["id"]: [i["id"] for i in c["items"]] for c in data["categories"]}
        self.assertEqual(cats["morning"][:6], ["m-kursi", "m-ikhlas", "m-falaq", "m-nas", "m-asbahna", "m-bika"])
        self.assertIn("e-kalimat", cats["evening"])
        self.assertNotIn("m-kalimat", cats["morning"])          # evening only
        self.assertNotIn("e-ilman", cats["evening"])            # morning only
        morning = {i["id"]: i for c in data["categories"] if c["id"] == "morning" for i in c["items"]}
        self.assertIn("العفو", build_adhkar.strip(morning["m-afiya"]["text"]).split("والعافية")[0])

    def test_market_dua_is_not_in_travel(self):
        data = json.loads((CONTENT / "duas.json").read_text(encoding="utf-8"))
        cats = {c["id"]: [i["id"] for i in c["items"]] for c in data["categories"]}
        self.assertNotIn("h-99-1", cats["travel"])
        self.assertIn("h-99-1", cats["social"])
        self.assertIn("h-7-1", cats["purity"])                  # entering the toilet
        self.assertIn("a-wasila", cats["adhan"])


if __name__ == "__main__":
    unittest.main()
