package com.basir.android

import com.basir.android.data.Operation
import com.basir.android.data.OutputMode
import com.basir.android.data.QualityReport
import com.basir.android.data.ReviewPage
import com.basir.android.data.TaskOptions
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CoreTests {
    @Test fun modeStringMatchesTheIphoneGrammar() {
        val convert = TaskOptions(outputMode = OutputMode.FULL)
        assertEquals("full|visuals|pdf:balanced|links|skip_blank|pdf_text|parallel:3", convert.encodedMode)
        val translate = TaskOptions(operation = Operation.TRANSLATE, targetLanguage = "fr", skipBlankPages = false)
        assertTrue(translate.encodedMode.startsWith("translate:fr|visuals"))
        assertTrue("skip_blank" !in translate.encodedMode)
    }

    @Test fun reviewPageSaysThePageNumberOnce() {
        val page = ReviewPage(8, listOf("الصفحة 8، حقل 2: اختلفت القراءة.", "سبب آخر"), 1)
        assertEquals("الصفحة 8: حقل 2: اختلفت القراءة.؛ سبب آخر (و1 ملاحظات أخرى)", page.spoken())
    }

    @Test fun reportSummaryIsOneSentence() {
        val report = QualityReport(sourcePages = 451, retainedPages = 449, skippedBlankPages = 2,
            reviewPages = listOf(ReviewPage(8)))
        assertEquals("قُرئت كل الصفحات (449 من 449)، وتُخطيت 2 صفحة فارغة، و1 صفحة قد تحتاج مراجعة سريعة.",
            report.summarySentence())
    }
}
