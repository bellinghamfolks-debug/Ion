package com.basir.android.docx

import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory
import java.io.File
import java.util.zip.ZipFile

sealed class Block {
    abstract val text: String
    data class Heading(val level: Int, override val text: String) : Block()
    data class Paragraph(override val text: String) : Block()
    data class Table(val rows: List<List<String>>) : Block() {
        override val text: String get() = rows.joinToString("\n") { it.joinToString("، ") }
    }
    data class Image(val description: String) : Block() { override val text get() = description }
}

/** A page of the original, recognised by Basir's "الصفحة N" headings. */
data class ReaderPage(val number: Int?, val startBlock: Int)

/**
 * Reads a Word file into blocks for the reader: headings (with level),
 * paragraphs, tables (rows of cells) and image descriptions.
 */
object DocxReader {
    /** Plain text (from Basir's quick reading) or a Word file. */
    fun read(file: File): List<Block> = if (file.extension.lowercase() == "txt") readText(file.readText()) else readDocx(file)

    fun readText(text: String): List<Block> = text.split(Regex("\\n\\s*\\n")).flatMap { part ->
        val trimmed = part.trim()
        val first = trimmed.lineSequence().firstOrNull().orEmpty()
        when {
            trimmed.isEmpty() -> emptyList()
            pageHeading.matches(first) -> listOfNotNull(Block.Heading(2, first),
                trimmed.substringAfter('\n', "").trim().takeIf { it.isNotEmpty() }?.let { Block.Paragraph(it) })
            else -> listOf(Block.Paragraph(trimmed))
        }
    }

    /** All the text, for questions, summaries and comparisons. */
    fun plainText(blocks: List<Block>): String = blocks.joinToString("\n\n") { it.text }

    private fun readDocx(file: File): List<Block> = ZipFile(file).use { zip ->
        val entry = zip.getEntry("word/document.xml") ?: return emptyList()
        val styles = zip.getEntry("word/styles.xml")?.let { headingStyles(zip.getInputStream(it).readBytes()) } ?: emptyMap()
        parse(zip.getInputStream(entry).readBytes(), styles)
    }

    /** styleId → heading level, from styles.xml (names "heading 1", "Title"...). */
    private fun headingStyles(xml: ByteArray): Map<String, Int> {
        val map = mutableMapOf<String, Int>()
        val parser = newParser(xml)
        var styleId: String? = null
        while (parser.next() != XmlPullParser.END_DOCUMENT) {
            if (parser.eventType != XmlPullParser.START_TAG) continue
            when (parser.name) {
                "style" -> styleId = attr(parser, "styleId")
                "name" -> {
                    val name = attr(parser, "val")?.lowercase() ?: continue
                    val level = when {
                        name == "title" -> 1
                        name.startsWith("heading ") -> name.removePrefix("heading ").toIntOrNull()
                        else -> null
                    }
                    if (level != null && styleId != null) map[styleId!!] = level
                }
            }
        }
        return map
    }

    private fun newParser(xml: ByteArray): XmlPullParser =
        XmlPullParserFactory.newInstance().apply { isNamespaceAware = false }.newPullParser().apply {
            setInput(xml.inputStream(), "UTF-8")
        }

    private fun attr(parser: XmlPullParser, local: String): String? {
        for (i in 0 until parser.attributeCount) {
            if (parser.getAttributeName(i).substringAfter(':') == local) return parser.getAttributeValue(i)
        }
        return null
    }

    fun parse(xml: ByteArray, headingStyles: Map<String, Int> = emptyMap()): List<Block> {
        val blocks = mutableListOf<Block>()
        val parser = newParser(xml)
        var tableDepth = 0
        var rows = mutableListOf<List<String>>()
        var row = mutableListOf<String>()
        val cell = StringBuilder()
        val paragraph = StringBuilder()
        var inParagraph = false
        var level = 0
        var inText = false
        while (parser.next() != XmlPullParser.END_DOCUMENT) {
            val name = parser.name?.substringAfter(':')
            when (parser.eventType) {
                XmlPullParser.START_TAG -> when (name) {
                    "tbl" -> { tableDepth++; if (tableDepth == 1) rows = mutableListOf() }
                    "tr" -> if (tableDepth == 1) row = mutableListOf()
                    "tc" -> if (tableDepth == 1) cell.clear()
                    "p" -> { inParagraph = true; paragraph.clear(); level = 0 }
                    "pStyle" -> attr(parser, "val")?.let { id ->
                        level = headingStyles[id] ?: Regex("(?i)heading(\\d)").find(id)?.groupValues?.get(1)?.toInt()
                            ?: if (id.equals("Title", true)) 1 else 0
                    }
                    "outlineLvl" -> attr(parser, "val")?.toIntOrNull()?.let { if (level == 0) level = it + 1 }
                    "t" -> inText = true
                    "tab" -> paragraph.append(' ')
                    "br" -> paragraph.append('\n')
                    "docPr" -> attr(parser, "descr")?.takeIf { it.isNotBlank() }?.let { description ->
                        // A short cue when the description follows as visible text.
                        if (!description.startsWith("صورة؛")) blocks.add(Block.Image(description))
                    }
                }
                XmlPullParser.TEXT -> if (inText) paragraph.append(parser.text)
                XmlPullParser.END_TAG -> when (name) {
                    "t" -> inText = false
                    "p" -> {
                        inParagraph = false
                        val text = paragraph.toString().trim()
                        if (tableDepth > 0) {
                            if (text.isNotEmpty()) { if (cell.isNotEmpty()) cell.append(' '); cell.append(text) }
                        } else if (text.isNotEmpty()) {
                            blocks.add(if (level in 1..6) Block.Heading(level, text) else Block.Paragraph(text))
                        }
                    }
                    "tc" -> if (tableDepth == 1) row.add(cell.toString().trim())
                    "tr" -> if (tableDepth == 1 && row.any { it.isNotEmpty() }) rows.add(row)
                    "tbl" -> { if (tableDepth == 1 && rows.isNotEmpty()) blocks.add(Block.Table(rows)); tableDepth-- }
                }
            }
        }
        return blocks
    }

    private val pageHeading = Regex("^(?:الصفحة|Source page|Page)\\s+(\\d+)$")

    /** Where each source page starts, for "go to page N" and review pages. */
    fun pages(blocks: List<Block>): List<ReaderPage> = blocks.mapIndexedNotNull { index, block ->
        if (block is Block.Heading) pageHeading.find(block.text.trim())?.let { ReaderPage(it.groupValues[1].toInt(), index) }
        else null
    }
}
