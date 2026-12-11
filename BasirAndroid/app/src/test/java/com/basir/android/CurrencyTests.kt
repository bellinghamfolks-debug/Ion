package com.basir.android

import com.basir.android.currency.Observation
import com.basir.android.currency.PrintedValue
import com.basir.android.currency.RiyalAmount
import com.basir.android.currency.RiyalNote
import com.basir.android.currency.RiyalNote.*
import com.basir.android.currency.Voter
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The iPhone's currency tests, case for case: every case that must stay quiet is pinned here. */
class CurrencyTests {
    private fun frame(note: RiyalNote?, confidence: Double, at: Double, printed: Set<RiyalNote> = emptySet()) =
        Observation(note, confidence, emptyMap(), printed, at)
    private fun said(n: RiyalNote) = Voter.Verdict.Note(n)

    @Test fun threeFramesConfirmedByThePrintedNumberNameTheNoteOnce() {
        val v = Voter()
        assertNull(v.add(frame(HUNDRED, 0.95, 0.0)))
        assertNull(v.add(frame(HUNDRED, 0.97, 0.1, setOf(HUNDRED))))
        assertEquals(said(HUNDRED), v.add(frame(HUNDRED, 0.96, 0.2)))
        assertNull(v.add(frame(HUNDRED, 0.96, 0.3, setOf(HUNDRED))))
        assertNull(v.add(frame(HUNDRED, 0.96, 1.5, setOf(HUNDRED))))
    }

    @Test fun theClassifierAloneNeverSpeaks() {
        val v = Voter(); repeat(8) { assertNotEquals(said(FIFTY), v.add(frame(FIFTY, 0.99, it / 10.0))) }
    }

    @Test fun thePrintedNumberAloneNeverSpeaks() {
        val v = Voter(); repeat(8) { assertNotEquals(said(FIFTY), v.add(frame(null, 0.0, it / 10.0, setOf(FIFTY)))) }
    }

    @Test fun twoPrintedValuesStaySilent() {
        val v = Voter()
        v.add(frame(FIVE_HUNDRED, 0.97, 0.0, setOf(FIFTY))); v.add(frame(FIVE_HUNDRED, 0.97, 0.1, setOf(FIVE_HUNDRED)))
        assertEquals(Voter.Verdict.Uncertain, v.add(frame(FIVE_HUNDRED, 0.97, 0.2)))
    }

    @Test fun disagreeingFramesStayUncertain() {
        val v = Voter()
        v.add(frame(HUNDRED, 0.95, 0.0)); v.add(frame(FIVE_HUNDRED, 0.95, 0.1))
        assertEquals(Voter.Verdict.Uncertain, v.add(frame(HUNDRED, 0.95, 0.2)))
    }

    @Test fun thePrintedNumberVetoesAContradictingModel() {
        val v = Voter()
        v.add(frame(TEN, 0.99, 0.0, setOf(HUNDRED))); v.add(frame(TEN, 0.99, 0.1))
        assertEquals(Voter.Verdict.Uncertain, v.add(frame(TEN, 0.99, 0.2)))
    }

    @Test fun printedNumberSpeaksWhenTheClassifierClearlySupportsIt() {
        val v = Voter(); val scores = mapOf(TEN to 0.5, TWO_HUNDRED to 0.45)
        v.add(Observation(TEN, 0.5, scores, setOf(TWO_HUNDRED), 0.0)); v.add(Observation(TEN, 0.5, scores, emptySet(), 0.1))
        assertEquals(said(TWO_HUNDRED), v.add(Observation(TEN, 0.5, scores, emptySet(), 0.2)))
    }

    @Test fun printedNumberTheClassifierDoesNotSupportStaysSilent() {
        val v = Voter(); val scores = mapOf(TEN to 0.7, TWO_HUNDRED to 0.2)
        v.add(Observation(TEN, 0.7, scores, setOf(TWO_HUNDRED), 0.0)); v.add(Observation(TEN, 0.7, scores, setOf(TWO_HUNDRED), 0.1))
        assertEquals(Voter.Verdict.Uncertain, v.add(Observation(TEN, 0.7, scores, setOf(TWO_HUNDRED), 0.2)))
    }

    @Test fun aPriceTagTheClassifierCallsNoNoteStaysSilent() {
        val v = Voter()
        v.add(frame(null, 0.95, 0.0, setOf(FIFTY))); v.add(frame(null, 0.95, 0.1, setOf(FIFTY)))
        assertEquals(Voter.Verdict.Uncertain, v.add(frame(null, 0.95, 0.2, setOf(FIFTY))))
    }

    @Test fun aNoteTakenAwayAndShownAgainIsNamedAgain() {
        val v = Voter()
        listOf(0.0, 0.1, 0.2).forEach { v.add(frame(FIVE, 0.95, it, setOf(FIVE))) }
        listOf(0.5, 1.0, 1.6).forEach { v.add(frame(null, 0.0, it)) }
        v.add(frame(FIVE, 0.95, 1.7, setOf(FIVE))); v.add(frame(FIVE, 0.95, 1.8))
        assertEquals(said(FIVE), v.add(frame(FIVE, 0.95, 1.9)))
    }

    @Test fun whileAddingUpTurningANoteOverDoesNotCountItTwice() {
        val v = Voter().apply { reshowGap = 2.0 }
        listOf(0.0, 0.1, 0.2).forEach { v.add(frame(FIFTY, 0.95, it, setOf(FIFTY))) }
        listOf(0.5, 1.0, 1.7).forEach { v.add(frame(null, 0.0, it)) }
        v.add(frame(FIFTY, 0.95, 1.8, setOf(FIFTY))); v.add(frame(FIFTY, 0.95, 1.9))
        assertNull(v.add(frame(FIFTY, 0.95, 2.0)))
    }

    @Test fun totalsAgreeWithTheirNumber() {
        assertEquals("8 ريالات", RiyalAmount.arabic(8)); assertEquals("70 ريالًا", RiyalAmount.arabic(70))
        assertEquals("100 ريال", RiyalAmount.arabic(100)); assertEquals("105 ريالات", RiyalAmount.arabic(105))
        assertEquals("150 ريالًا", RiyalAmount.arabic(150))
    }

    @Test fun printedValuesIgnoreSerialNumbersAndReadArabicDigitsAndWords() {
        assertEquals(emptySet<RiyalNote>(), PrintedValue.notes(listOf("123456789", "SAMA")))
        assertEquals(setOf(HUNDRED), PrintedValue.notes(listOf("١٠٠")))
        assertEquals(setOf(FIVE_HUNDRED), PrintedValue.notes(listOf("خمسمائة ريال")))
        assertEquals(setOf(TWO_HUNDRED), PrintedValue.notes(listOf("مائتا ريال", "200")))
        assertEquals(setOf(FIFTY), PrintedValue.notes(listOf("FIFTY RIYALS", "50")))
    }

    @Test fun eachNoteHasItsOwnHapticCount() {
        assertEquals(RiyalNote.entries.size, RiyalNote.entries.map { it.taps }.toSet().size)
        assertEquals(TWO_HUNDRED, RiyalNote.of("200")); assertNull(RiyalNote.of("none"))
    }
}
