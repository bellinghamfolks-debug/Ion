package com.basir.android

import com.basir.android.data.DocumentSummary
import com.basir.android.data.TaskOptions
import com.basir.android.data.Operation
import com.basir.android.data.VideoDescription
import com.basir.android.data.clockTime
import com.basir.android.docx.Block
import com.basir.android.docx.DocxReader
import com.basir.android.ui.Redactor
import com.basir.android.ui.TextDiff
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FeatureTests {
    @Test fun diffFindsAddedRemovedAndChanged() {
        val changes = TextDiff.compare(listOf("أ", "ب", "ج", "د"), listOf("أ", "ب2", "ج", "هـ", "د"))
        assertEquals(listOf("changed", "added"), changes.map { it.kind })
        assertEquals("ب2", changes[0].after)
        assertTrue(TextDiff.compare(listOf("نص  واحد"), listOf("نص واحد")).isEmpty())
    }

    @Test fun summaryParses() {
        val s = DocumentSummary.parse("""{"summary":{"language":"ar","template":"general","document_type":"عقد",
            "one_line":{"text":"سطر"},"short":{"text":"قصير"},"easy_read":{"text":""},
            "key_points":[{"text":"نقطة","kind":"date","locations":[{"file":0,"page":3}],"verified":true,"deadline":"1 مايو"}],
            "quiz":[{"question":"س","choices":["أ","ب"],"answer_index":1}],
            "verification":{"points_total":4,"points_verified":3,"pages_total":10,"pages_covered":9}}}""")
        assertEquals("عقد", s.documentType)
        assertEquals("نقطة، الموعد: 1 مايو، الصفحة 3", s.keyPoints[0].spoken())
        assertEquals(1, s.quiz[0].answer)
        assertEquals(9, s.pagesCovered)
    }

    @Test fun videoCuesFollowScenes() {
        val v = VideoDescription.parse("""{"title":"ت","chapters":[{"start":0,"title":"البداية"}],
            "scenes":[{"start":0,"end":5,"description":"رجل يدخل"},{"start":65,"end":70,"description":"باب يُغلق"}],
            "on_screen_text":[{"time":66,"text":"خروج"}],"dialogue":[{"start":30,"end":32,"speaker":"أحمد","translation":"مرحبًا"}],
            "segments_described":1,"segments_total":2}""")
        val cues = v.cues(withDialogue = true)
        assertEquals(listOf(0, 30, 65), cues.map { it.first })
        assertTrue(cues[0].second.startsWith("فصل: البداية"))
        assertTrue(cues[2].second.contains("خروج"))
        assertTrue(v.isPartial)
        assertEquals("1:05", clockTime(65)); assertEquals("1:00:05", clockTime(3605))
    }

    @Test fun privateDetailsAreFound() {
        assertTrue(Redactor.isSensitive("جوال: ٠٥٥٠١٢٣٤٥٦٧", emptyList()))
        assertTrue(Redactor.isSensitive("mail me at a.b@example.com", emptyList()))
        assertTrue(Redactor.isSensitive("SA03 8000 0000 6080 1016 7519", emptyList()))
        assertTrue(Redactor.isSensitive("الاسم: فلان", listOf("فلان")))
        assertFalse(Redactor.isSensitive("الصفحة 12 من 40", emptyList()))
    }

    @Test fun quickReadingTextBecomesPages() {
        val blocks = DocxReader.readText("الصفحة 1\nسطر أول\n\nفقرة ثانية\n\nالصفحة 2\nنص")
        assertTrue(blocks[0] is Block.Heading)
        assertEquals(listOf(1, 2), DocxReader.pages(blocks).map { it.number })
    }

    @Test fun modesMatchTheServerGrammar() {
        val m = TaskOptions(wantsSummary = true, includeMath = true, rotation = 90).encodedMode
        assertTrue(m.startsWith("full|visuals|pdf:balanced"))
        assertTrue(m.endsWith("|math|rotate:90|summary"))
        assertEquals("video_dialogue", TaskOptions(operation = Operation.DESCRIBE_VIDEO, rawMode = "video_dialogue").encodedMode)
    }
}
