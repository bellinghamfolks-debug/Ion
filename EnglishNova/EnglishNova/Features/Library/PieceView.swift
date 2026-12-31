import SwiftUI

/// Listen to one piece: plays with the phone locked, follows the text, any word opens its meaning, then the questions.
struct PieceView: View {
    let piece: LibraryPiece
    var domain: AdvancedSkillDomain = .listening
    /// The rest of the series, to go on to the next chapter or episode.
    var following: [LibraryPiece] = []
    /// Real-life listening starts without the text.
    var hearFirst = false

    @EnvironmentObject private var container: AppContainer
    @ObservedObject private var player = LongPlayer.shared
    @AppStorage("library.translation") private var showsTranslation = false
    @AppStorage("library.accent") private var accent = "original"
    @State private var wordsLine: IndexedLine?
    @State private var heard = false
    @State private var textChoice: Bool?
    @State private var comeback: [ReviewCard] = []
    @State private var added = false
    @State private var downloading = false
    @State private var downloaded = false
    @State private var practising: SpeechDrillText?

    struct IndexedLine: Identifiable { let id: Int; let line: LibraryLine }

    private var showsText: Bool { textChoice ?? !hearFirst }
    private var isMine: Bool { player.isPlaying && player.sourceID == piece.id }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    SpokenEnglish(piece.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text(piece.titleAr).font(.headline).foregroundStyle(.secondary)
                    Text(LfE("المستوى %@ • قرابة %@ دقائق", "Level %@ • about %@ min", piece.level, "\(piece.minutes)"))
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let goal = piece.goalAr { Text(goal) }
                }
                playerCard
                if !piece.words.isEmpty {
                    DisclosureGroup(LE("كلمات تساعدك قبل أن تبدأ", "Words to know first")) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(piece.words) { WordRow(english: $0.en, arabic: $0.ar, example: $0.example ?? "") }
                            Button(added ? LE("أُضيفت إلى مراجعتك", "Added to your review") : LE("أضف هذه الكلمات إلى مراجعتي", "Add these words to my review"),
                                   systemImage: added ? "checkmark.circle.fill" : "plus.circle.fill") { addWords() }
                                .disabled(added)
                        }
                        .padding(.top, 8)
                    }
                }
                if !comeback.isEmpty {
                    InfoCard(title: LE("كلمات من مراجعتك ستلقاها هنا", "Words from your review you'll meet here"), systemImage: "arrow.triangle.2.circlepath", tint: AppTheme.accentTeal) {
                        SpokenEnglish(comeback.prefix(8).map(\.word.english).joined(separator: ", ")).fontWeight(.semibold)
                        Text(LE("حاول أن تتذكر معنى كل كلمة حين تصل إليها، قبل أن تفتح الترجمة.", "When you reach each one, try to recall its meaning before opening the translation."))
                    }
                }
                if let phrases = piece.phrases {
                    InfoCard(title: LE("عبارات تستخدمها كما هي", "Phrases to use as they are"), systemImage: "quote.bubble.fill") {
                        ForEach(phrases) { WordRow(english: $0.en, arabic: $0.ar) }
                    }
                }
                transcript
                QuizBlock(questions: piece.quiz) { score in
                    Task { await container.finishedLibrary(piece.id, title: piece.titleAr, domain: domain, level: piece.level, score: score, minutes: piece.minutes) }
                }
                if let roleplay = piece.roleplay {
                    InfoCard(title: LE("جرّبها مع مدرّسك", "Try it with your teacher"), systemImage: "phone.bubble.fill") {
                        Text(LE("يمثّل المدرّس الطرف الآخر في هذا الموقف نفسه.", "Your teacher plays the other person in this same situation."))
                        NavigationLink(LE("ابدأ التمثيل", "Start the role-play")) { LiveTutorCallView(customScenario: roleplay) }
                    }
                }
                if let next = following.first {
                    NavigationLink { PieceView(piece: next, domain: domain, following: Array(following.dropFirst())) } label: {
                        Label(LfE("التالي: %@", "Next: %@", next.title), systemImage: "forward.end.fill")
                            .frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("LibraryPiece")
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(domain == .reading ? LE("قراءة", "Reading") : LE("استماع", "Listening"))
        .task {
            let cards = await container.vocabularyRepository.allCards().filter { $0.lastReviewedAt != nil && !ProgressForecast.isMastered($0) }
            comeback = await LibraryStore.shared.returning(cards, in: piece)
        }
        .sheet(item: $wordsLine) { SentenceWordsView(line: $0.line) }
        .sheet(item: $practising) { item in NavigationStack { SpeechDrillView(text: item.text) } }
        .accessibilityAction(.magicTap) { isMine ? player.toggle() : start() }
        .onChange(of: player.currentLine) { _, line in if isMine, let line { LibraryBookmarks.save(piece.id, position: line) } }
    }

    // MARK: - Player

    private var playerCard: some View {
        InfoCard(title: LE("المشغّل", "Player"), systemImage: "headphones") {
            HStack(spacing: 12) {
                Button { player.repeatLine() } label: {
                    Image(systemName: "gobackward").frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .accessibilityLabel(LE("أعد الجملة", "Repeat sentence"))
                .accessibilityHint(LE("مرة ثانية تعيدها ببطء", "Again repeats it slowly"))
                .disabled(!isMine)
                Button { isMine ? player.toggle() : start() } label: {
                    Image(systemName: isMine && !player.isPaused ? "pause.fill" : "play.fill")
                        .font(.title2).frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel(isMine ? (player.isPaused ? LE("متابعة", "Resume") : LE("إيقاف مؤقت", "Pause")) : LE("تشغيل", "Play"))
                .accessibilityIdentifier("library.play")
                Button { player.nextLine() } label: {
                    Image(systemName: "goforward").frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight)
                }
                .accessibilityLabel(LE("الجملة التالية", "Next sentence"))
                .disabled(!isMine)
            }
            .buttonStyle(.bordered)
            if isMine, let line = player.currentLine {
                ProgressView(value: Double(line + 1), total: Double(max(1, piece.lines.count)))
                    .accessibilityLabel(LE("موضع الاستماع", "Position"))
                    .accessibilityValue(LfE("الجملة %@ من %@", "Sentence %@ of %@", "\(line + 1)", "\(piece.lines.count)"))
            }
            if isMine, player.usesPhoneVoice {
                Text(LE("تسمع الآن صوت جوالك، لأن الصوت البشري لهذا المقطع غير متاح في هذه اللحظة.", "You are hearing your phone's voice: the human voice for this piece isn't available right now."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Picker(LE("السرعة", "Speed"), selection: $player.rate) {
                Text(LE("بطيئة جدًا", "Very slow")).tag(Float(0.7))
                Text(LE("بطيئة", "Slow")).tag(Float(0.85))
                Text(LE("عادية", "Normal")).tag(Float(1))
                Text(LE("سريعة", "Fast")).tag(Float(1.15))
                Text(LE("سريعة جدًا", "Very fast")).tag(Float(1.3))
            }
            Picker(LE("اللكنة", "Accent"), selection: $accent) {
                Text(LE("الأصوات الأصلية", "Original voices")).tag("original")
                Text(LE("بريطانية", "British")).tag("uk")
                Text(LE("أسترالية", "Australian")).tag("au")
                Text(LE("هندية واسكتلندية", "Indian and Scottish")).tag("mix")
            }
            .onChange(of: accent) { _, _ in if isMine { start(from: player.currentLine ?? 0) } }
            Picker(LE("تدريب على الضجيج", "Background noise"), selection: $player.noise) {
                ForEach(LongPlayer.Noise.allCases) { Text($0.title).tag($0) }
            }
            Button { download() } label: {
                Label(downloading ? LE("جارٍ التنزيل…", "Downloading…") : (downloaded ? LE("محفوظ للاستماع دون إنترنت", "Saved for offline") : LE("نزّله للاستماع دون إنترنت", "Download for offline")),
                      systemImage: downloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                    .frame(minHeight: 44)
            }
            .disabled(downloading || downloaded)
            Text(LE("يستمر الصوت والهاتف مقفل. من السماعة: ضغطة للإيقاف والمتابعة، والتالي للجملة التالية، والسابق لإعادة الجملة.",
                    "Sound goes on with the phone locked. On earphones: one press pauses, next skips a sentence, previous repeats it."))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var transcript: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(LE("النص", "Text")).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(showsText ? LE("إخفاء النص", "Hide text") : LE("إظهار النص", "Show text")) { textChoice = !showsText }
            }
            if !showsText, hearFirst { Text(LE("اسمع المقطع مرتين دون النص، ثم أجب عن الأسئلة، وبعدها افتح النص لتتأكد.", "Listen twice without the text, answer the questions, then open the text to check.")) }
            Toggle(LE("الترجمة العربية", "Arabic translation"), isOn: $showsTranslation)
            if showsText {
                ForEach(Array(piece.lines.enumerated()), id: \.offset) { index, line in row(line, index: index) }
            }
        }
    }

    private func row(_ line: LibraryLine, index: Int) -> some View {
        let current = isMine && player.currentLine == index
        return VStack(alignment: .leading, spacing: 4) {
            if !line.speaker.isEmpty, line.speaker != "Narrator" { SpokenEnglish(line.speaker).font(.caption.bold()).foregroundStyle(AppTheme.brand) }
            SpokenEnglish(line.text).fontWeight(current ? .bold : .regular)
            if showsTranslation { Text(line.ar).font(.subheadline).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(current ? AnyShapeStyle(AppTheme.brand.opacity(0.14)) : AnyShapeStyle(AppTheme.cardSurface),
                    in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { wordsLine = IndexedLine(id: index, line: line) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(LE("انقر مرتين لاختيار كلمة منها", "Double-tap to pick a word from it"))
        .accessibilityAction(named: LE("شغّل من هنا", "Play from here")) { start(from: index) }
        .accessibilityAction(named: LE("الترجمة", "Translation")) { AccessibilityNotification.Announcement(line.ar).post() }
        .accessibilityAction(named: LE("قلها وقيّم نطقي", "Say it and check my pronunciation")) { practising = SpeechDrillText(text: line.text) }
        .contextMenu {
            Button(LE("شغّل من هنا", "Play from here"), systemImage: "play") { start(from: index) }
            Button(LE("قلها وقيّم نطقي", "Say it and check my pronunciation"), systemImage: "waveform.and.mic") { practising = SpeechDrillText(text: line.text) }
        }
    }

    // MARK: - Actions

    private func addWords() {
        added = true
        Task {
            await container.vocabularyRepository.add(words: piece.words.map { word in
                let line = piece.lines.first { $0.text.range(of: word.en, options: .caseInsensitive) != nil }
                return VocabularyWord(id: "saved-" + word.en.lowercased(), english: word.en, arabic: word.ar, example: line?.text ?? "", exampleArabic: line?.ar ?? "", partOfSpeech: "", phonetic: nil)
            })
            FeedbackSoundEngine.shared.play(.saved)
        }
    }

    private var steps: [LongPlayer.Step] {
        piece.lines.enumerated().map { index, line in
            .init(kind: .say(text: line.text, voice: Self.voice(line.voice, accent: accent), style: line.voice == "narrator" ? "story" : "dialogue"), line: index)
        }
    }

    /// The same speaker in another accent: women stay women, men stay men, and each speaker keeps one voice.
    static func voice(_ original: String, accent: String) -> String {
        let male = original.hasSuffix("-male") || original == "narrator"
        switch accent {
        case "uk": return male ? "uk-male" : "uk-female"
        case "au": return male ? "au-male" : "au-female"
        case "mix": return male ? "in-male" : "sc-female"
        default: return original
        }
    }

    private func start(from line: Int? = nil) {
        let saved = LibraryBookmarks.position(piece.id)
        let from = line ?? (saved < piece.lines.count - 1 ? saved : 0)
        player.onFinish = {
            LibraryBookmarks.save(piece.id, position: 0)
            AccessibilityNotification.Announcement(piece.quiz.isEmpty ? LE("انتهى المقطع", "Finished") : LE("انتهى المقطع. الأسئلة أسفل النص.", "Finished. The questions are below the text.")).post()
        }
        player.play(steps, title: piece.title, sourceID: piece.id, fromLine: from)
    }

    private func download() {
        downloading = true
        let items = steps
        Task {
            var complete = true
            for step in items {
                guard case .say(let text, let voice, let style) = step.kind else { continue }
                if await NaturalVoiceStore.shared.clip(text: text, voice: voice, style: style) == nil { complete = false }
            }
            downloading = false
            downloaded = complete
            AccessibilityNotification.Announcement(complete ? LE("اكتمل التنزيل", "Downloaded") : LE("لم يكتمل التنزيل. حاول والإنترنت متاح.", "Not everything was downloaded. Try again when online.")).post()
        }
    }
}
