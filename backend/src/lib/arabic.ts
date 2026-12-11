// Mirrors PrayerKit/ArabicNormalizer.swift and content/build_content.py. Keep all three in sync.
const DROP: Array<[number, number]> = [[0x0610, 0x061a], [0x064b, 0x065f], [0x0670, 0x0670], [0x06d6, 0x06ed],
  [0x0640, 0x0640], [0x08d3, 0x08ff], [0x0621, 0x0621]];
const MAP: Record<number, number> = {
  0x0622: 0x0627, 0x0623: 0x0627, 0x0625: 0x0627, 0x0671: 0x0627, 0x0672: 0x0627, 0x0673: 0x0627,
  0x0649: 0x064a, 0x0629: 0x0647, 0x0624: 0x0648, 0x0626: 0x064a, 0x06cc: 0x064a, 0x06a9: 0x0643,
};

export function normalizeArabic(text: string): string {
  let out = "";
  for (const ch of text) {
    const v = ch.codePointAt(0)!;
    if (DROP.some(([a, b]) => v >= a && v <= b)) continue;
    out += String.fromCodePoint(MAP[v] ?? v);
  }
  return out.split(/\s+/).filter(Boolean).join(" ");
}

/** Search terms for FTS: normalized words of 3+ letters, de-duplicated, at most `max`. */
export function searchTerms(question: string, max = 8): string[] {
  const words = normalizeArabic(question.toLowerCase()).replace(/[^\p{L}\p{N}\s]/gu, " ").split(/\s+/);
  const seen = new Set<string>();
  for (const w of words) {
    if (w.length >= 3 && !STOP.has(w)) seen.add(w);
    if (seen.size >= max) break;
  }
  return [...seen];
}

const STOP = new Set(["the", "and", "what", "when", "how", "does", "about", "with", "that", "this", "for", "are", "can",
  "ما", "ماذا", "هل", "كيف", "متي", "التي", "الذي", "هذا", "هذه", "علي", "الي", "في", "من", "عن", "لماذا"]);
