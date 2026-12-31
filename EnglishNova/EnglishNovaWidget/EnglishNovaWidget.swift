import SwiftUI
import WidgetKit

struct WordEntry: TimelineEntry {
    let date: Date
    let word: DailyWord?
    let due: Int?
    var left: Int?
}

struct WordProvider: TimelineProvider {
    func placeholder(in context: Context) -> WordEntry {
        WordEntry(date: .now, word: DailyWord(w: "journey", ar: "رحلة", ex: "The journey took two days.", exAr: "استغرقت الرحلة يومين."), due: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (WordEntry) -> Void) { completion(entry(.now)) }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WordEntry>) -> Void) {
        let tomorrow = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
        completion(Timeline(entries: [entry(.now), entry(tomorrow)], policy: .after(tomorrow.addingTimeInterval(60))))
    }

    private func entry(_ date: Date) -> WordEntry {
        let shared = DailyWord.shared(on: date)
        return WordEntry(date: date, word: shared?.word ?? DailyWord.today(from: DailyWord.all(), date: date), due: shared?.due, left: shared?.left)
    }
}

struct WordWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WordEntry

    var body: some View {
        Group {
            if let word = entry.word {
                switch family {
                case .accessoryInline: Text("\(word.w): \(word.ar)")
                case .accessoryRectangular:
                    VStack(alignment: .leading) {
                        Text(english(word.w)).font(.headline)
                        Text(word.ar)
                        dueText
                    }
                default:
                    VStack(alignment: .leading, spacing: 4) {
                        Text("كلمة اليوم").font(.caption).foregroundStyle(.secondary)
                        Text(english(word.w)).font(.title2.bold()).minimumScaleFactor(0.6)
                        Text(word.ar).font(.headline)
                        if family == .systemMedium { Text(english(word.ex)).font(.subheadline) }
                        Spacer(minLength: 0)
                        dueText
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            } else { Text("افتح EnglishNova") }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .accessibilityElement(children: .combine)
        .containerBackground(.background, for: .widget)
        .widgetURL(URL(string: "englishnova://review"))
    }

    @ViewBuilder private var dueText: some View {
        if let left = entry.left {
            Text(left == 0 ? "انتهى يومك، أحسنت" : "بقي من يومك: \(left) د").font(.caption).accessibilityLabel(left == 0 ? "انتهى يومك، أحسنت" : "بقي من يومك \(left) دقيقة")
        } else if let due = entry.due { Text(due == 0 ? "لا مراجعات اليوم" : "للمراجعة: \(due)").font(.caption) }
    }

    /// Marked as English, so VoiceOver reads it with an English voice.
    private func english(_ text: String) -> AttributedString {
        var value = AttributedString(text)
        value.languageIdentifier = "en-US"
        return value
    }
}

@main
struct EnglishNovaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "EnglishNovaWord", provider: WordProvider()) { WordWidgetView(entry: $0) }
            .configurationDisplayName("كلمة اليوم")
            .description("كلمة جديدة كل يوم، وما بقي من يومك.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}
