"""Tests the content builder against a small synthetic fixture.

The fixture text is placeholder Arabic written for the test (not Quran text),
so no religious text is reproduced here. Run: python3 -m unittest content/tests/test_build_content.py
"""
import pathlib, sqlite3, sys, tempfile, unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import build_content as bc  # noqa: E402

META = """<?xml version="1.0" encoding="utf-8"?>
<quran>
 <suras alias="chapters">
  <sura index="1" ayas="3" start="0" name="سورة أ" tname="Alpha" ename="The First" type="Meccan" order="1" rukus="1"/>
  <sura index="2" ayas="2" start="3" name="سورة ب" tname="Beta" ename="The Second" type="Medinan" order="2" rukus="1"/>
 </suras>
 <juzs alias="parts"><juz index="1" sura="1" aya="1"/><juz index="2" sura="2" aya="1"/></juzs>
 <quarters alias="hizbs"><quarter index="1" sura="1" aya="1"/><quarter index="2" sura="1" aya="3"/></quarters>
 <pages><page index="1" sura="1" aya="1"/><page index="2" sura="1" aya="3"/><page index="3" sura="2" aya="2"/></pages>
 <sajdas><sajda index="1" sura="2" aya="2" type="obligatory"/></sajdas>
</quran>
"""

UTHMANI = """1|1|نَصٌّ تَجْرِيبِيٌّ أَوَّلُ
1|2|كَلِمَاتٌ لِلِاخْتِبَارِ
1|3|ٱلْمَكْتَبَةُ مَفْتُوحَةٌ
2|1|سَطْرٌ ثَانٍ
2|2|نِهَايَةُ ٱلنَّصِّ
# test notice line
"""


class BuildTests(unittest.TestCase):
    def setUp(self):
        self.dir = pathlib.Path(tempfile.mkdtemp())
        (self.dir / "quran-uthmani.txt").write_text(UTHMANI, "utf-8")
        (self.dir / "quran-simple.txt").write_text(UTHMANI, "utf-8")
        (self.dir / "quran-data.xml").write_text(META, "utf-8")
        self.out = self.dir / "out.sqlite"
        bc.main(["--from-dir", str(self.dir), "--out", str(self.out), "--allow-partial", "--content-version", "7"])
        self.db = sqlite3.connect(self.out)

    def test_schema_and_counts(self):
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM surah").fetchone()[0], 2)
        self.assertEqual(self.db.execute("SELECT COUNT(*) FROM ayah").fetchone()[0], 5)
        self.assertEqual(self.db.execute("SELECT value FROM meta WHERE key='content_version'").fetchone()[0], "7")
        self.assertIn("test notice line", self.db.execute("SELECT value FROM meta WHERE key='tanzil_notice'").fetchone()[0])

    def test_positions(self):
        rows = self.db.execute("SELECT surah, number, juz, page, hizb_quarter, sajda FROM ayah ORDER BY id").fetchall()
        self.assertEqual(rows[0], (1, 1, 1, 1, 1, 0))
        self.assertEqual(rows[2], (1, 3, 1, 2, 2, 0))
        self.assertEqual(rows[4], (2, 2, 2, 3, 2, 2))
        self.assertEqual(self.db.execute("SELECT first_page, revelation FROM surah WHERE id=2").fetchone(), (2, "Medinan"))

    def test_search_without_diacritics(self):
        # Hamza on alef and ta marbuta are unified; harakat and wasla are dropped.
        q = bc.normalize("المكتبة")
        hits = self.db.execute("SELECT rowid FROM ayah_fts WHERE ayah_fts MATCH ?", (f'"{q}"*',)).fetchall()
        self.assertEqual([h[0] for h in hits], [3])
        q2 = bc.normalize("اول")
        self.assertEqual(len(self.db.execute("SELECT rowid FROM ayah_fts WHERE ayah_fts MATCH ?", (f'"{q2}"*',)).fetchall()), 1)

    def test_normalizer_matches_swift_rules(self):
        self.assertEqual(bc.normalize("إِنَّ ٱللَّهَ"), "ان الله")
        self.assertEqual(bc.normalize("مُوسَىٰ"), "موسي")
        self.assertEqual(bc.normalize("رَحْمَةٌ"), "رحمه")
        self.assertEqual(bc.normalize("سـلام   عليكم"), "سلام عليكم")

    def test_full_build_rejects_incomplete_text(self):
        with self.assertRaises(SystemExit):
            bc.main(["--from-dir", str(self.dir), "--out", str(self.dir / "x.sqlite")])

    def test_mismatched_text_is_rejected(self):
        (self.dir / "quran-simple.txt").write_text(UTHMANI.replace("2|2|", "2|3|"), "utf-8")
        with self.assertRaises(SystemExit):
            bc.main(["--from-dir", str(self.dir), "--out", str(self.dir / "y.sqlite"), "--allow-partial"])


if __name__ == "__main__":
    unittest.main()


class HadithSpellingTests(unittest.TestCase):
    def test_final_yaa_typos_are_fixed_and_real_words_kept(self):
        fix = bc.fix_hadith_spelling
        self.assertEqual(fix("مع القرآن فى صحيفة"), "مع القرآن في صحيفة")
        self.assertEqual(fix("الجريد الذى هو سقف"), "الجريد الذي هو سقف")
        self.assertEqual(fix("الروح من أمر ربى، وما"), "الروح من أمر ربي، وما")
        self.assertEqual(fix("اكتبوا لأبى شاه"), "اكتبوا لأبي شاه")
        self.assertEqual(fix("\u064a\u064f\u0628\u064e\u0651\u0650\u0646\u064f النبي"), "يُبَيِّنُ النبي")
        # Words that really end in alif maqsura stay: Mina, "built", "meant", "on".
        for kept in ("إلى منى", "من بنى لله مسجدا", "وإياهما عنى الله", "على الصلاة", "فىء"):
            self.assertEqual(fix(kept), kept)

