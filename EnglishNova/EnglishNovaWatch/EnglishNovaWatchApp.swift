import AVFoundation
import SwiftUI
import WatchKit

/// Works on its own, without the phone: today's word and a quick round of ten.
@main
struct EnglishNovaWatchApp: App {
    var body: some Scene { WindowGroup { NavigationStack { WatchHome() }.environment(\.layoutDirection, .rightToLeft) } }
}

@MainActor
final class WatchVoice: ObservableObject {
    private let synthesizer = AVSpeechSynthesizer()
    func say(_ text: String) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.45
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }
}

struct WatchHome: View {
    @StateObject private var voice = WatchVoice()
    private let words = DailyWord.all()

    var body: some View {
        List {
            if let word = DailyWord.today(from: words) {
                Section("كلمة اليوم") {
                    Button { voice.say(word.w + ". " + word.ex) } label: {
                        VStack(alignment: .leading) {
                            Text(english(word.w)).font(.headline)
                            Text(word.ar)
                            Text(english(word.ex)).font(.footnote)
                        }
                    }
                    .accessibilityHint("انقر مرتين لسماعها")
                }
            }
            NavigationLink("راجع عشر كلمات") { WatchRound(words: WatchMemory.next(from: words), voice: voice) }
        }
        .navigationTitle("EnglishNova")
    }
}

/// Remembers on the watch which words were hard, and brings them back first.
enum WatchMemory {
    private static var scores: [String: Int] {
        get { UserDefaults.standard.dictionary(forKey: "scores") as? [String: Int] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "scores") }
    }
    static func next(from words: [DailyWord]) -> [DailyWord] {
        let known = scores
        return Array(words.shuffled().sorted { (known[$0.w] ?? 0) < (known[$1.w] ?? 0) }.prefix(10))
    }
    static func record(_ word: String, known: Bool) { scores[word] = known ? (scores[word] ?? 0) + 1 : -1 }
}

struct WatchRound: View {
    let words: [DailyWord]
    @ObservedObject var voice: WatchVoice
    @State private var index = 0
    @State private var shown = false
    @State private var right = 0

    var body: some View {
        ScrollView {
            if words.indices.contains(index) {
                let word = words[index]
                VStack(spacing: 10) {
                    Text("\(index + 1) من \(words.count)").font(.footnote)
                    Text(english(word.w)).font(.title3.bold())
                    if shown {
                        Text(word.ar)
                        Button("عرفتها") { next(word, known: true) }.tint(.green)
                        Button("نسيتها") { next(word, known: false) }.tint(.orange)
                    } else {
                        Button("أظهر المعنى") { shown = true }
                    }
                }
                .onAppear { voice.say(word.w) }
                .id(index)
            } else {
                Text("عرفت \(right) من \(words.count)").font(.headline)
            }
        }
    }

    private func next(_ word: DailyWord, known: Bool) {
        WatchMemory.record(word.w, known: known)
        WKInterfaceDevice.current().play(known ? .success : .retry)
        if known { right += 1 }
        shown = false
        index += 1
        if index == words.count { WKInterfaceDevice.current().play(.notification) }
    }
}

private func english(_ text: String) -> AttributedString {
    var value = AttributedString(text)
    value.languageIdentifier = "en-US"
    return value
}
