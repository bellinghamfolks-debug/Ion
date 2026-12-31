import SwiftUI

/// Private groups with a shared weekly goal, joined with a code.
struct GroupsView: View {
    @State private var groups: [StudyGroup] = []
    @State private var loading = true
    @State private var problem: String?
    @State private var name = ""
    @State private var code = ""
    @State private var leaving: StudyGroup?

    var body: some View {
        List {
            if loading { ProgressView(LE("جارٍ التحميل", "Loading")) }
            if let problem { Text(problem) }
            ForEach(groups) { group in
                Section(group.name) {
                    let goal = max(1, group.challenge.goal)
                    ProgressView(value: min(1, Double(group.challenge.points) / Double(goal))) {
                        Text(group.challenge.done ? LE("حققتم هدف هذا الأسبوع معًا!", "You reached this week's goal together!") : LfE("هدف الأسبوع المشترك: %@ من %@ نقطة", "This week's shared goal: %@ of %@ points", "\(group.challenge.points)", "\(goal)"))
                    }
                    ForEach(group.members) { member in
                        HStack {
                            Text(verbatim: "\(member.rank). \u{2068}\(member.name)\u{2069}" + (member.isMe ? LE(" (أنت)", " (you)") : ""))
                            Spacer()
                            Text(LfE("%@ نقطة", "%@ points", "\(member.weeklyPoints)")).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        .swipeActions {
                            if group.isOwner, !member.isMe, let id = member.memberID {
                                Button(LE("إخراج", "Remove"), role: .destructive) { act { await LearningService.shared.remove(member: id, from: group.code).map { _ in () } } }
                            }
                        }
                    }
                    ShareLink(item: LfE("انضم إلى مجموعتي «%@» في EnglishNova بالرمز %@", "Join my group “%@” in EnglishNova with the code %@", group.name, group.code)) {
                        Label(LfE("ادعُ صديقًا، الرمز: %@", "Invite a friend, code: %@", group.code.map(String.init).joined(separator: " ")), systemImage: "person.badge.plus")
                    }
                    Button(LE("مغادرة المجموعة", "Leave group"), role: .destructive) { leaving = group }
                }
            }
            Section {
                TextField(LE("اسم المجموعة", "Group name"), text: $name)
                Button(LE("أنشئ مجموعة", "Create a group")) { act { await LearningService.shared.createGroup(name: name).map { _ in name = "" } } }
                    .disabled(name.trimmingCharacters(in: .whitespaces).count < 2)
                TextField(LE("رمز الدعوة", "Invitation code"), text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled().environment(\.layoutDirection, .leftToRight)
                Button(LE("انضم", "Join")) { act { await LearningService.shared.joinGroup(code: code.trimmingCharacters(in: .whitespaces)).map { _ in code = "" } } }
                    .disabled(code.trimmingCharacters(in: .whitespaces).count < 4)
            } header: {
                Text(LE("مجموعة جديدة", "New group"))
            } footer: {
                Text(LE("يرى أعضاء المجموعة اسمك في التطبيق ونقاط أسبوعك فقط. لا يدخلها أحد دون الرمز.", "Members see only your name in the app and your points this week. No one gets in without the code."))
            }
        }
        .diagnosticsScreen("Groups")
        .navigationTitle(LE("مجموعات الأصدقاء", "Friend groups"))
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog(LE("تغادر المجموعة؟", "Leave this group?"), isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }), titleVisibility: .visible, presenting: leaving) { group in
            Button(LE("مغادرة", "Leave"), role: .destructive) { act { await LearningService.shared.remove(from: group.code).map { _ in () } } }
        }
    }

    private func load() async {
        switch await LearningService.shared.groups() {
        case .success(let value): groups = value; problem = nil
        case .failure(let error): problem = error.message
        }
        loading = false
    }

    private func act(_ work: @escaping () async -> Result<Void, LearningServiceError>) {
        Task {
            switch await work() {
            case .success: FeedbackSoundEngine.shared.play(.success); await load()
            case .failure(let error):
                problem = error.message
                AccessibilityNotification.Announcement(error.message).post()
            }
        }
    }
}

/// A certificate for every finished level, which anyone can check with its code.
struct CertificatesView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var levels: [CertificateLevel] = []
    @State private var problem: String?
    @State private var name = ""
    @State private var busy = false

    var body: some View {
        List {
            Section {
                TextField(LE("اسمك كما يظهر في الشهادة", "Your name as it appears on the certificate"), text: $name)
                if let problem { Text(problem) }
                if levels.isEmpty, problem == nil { ProgressView(LE("جارٍ التحميل", "Loading")) }
            } footer: {
                Text(LE("شهادة إتمام من التطبيق لدروس المستوى، وليست شهادة رسمية معتمدة. من يملك الرمز يستطيع التحقق منها، ويرى الاسم والمستوى والتاريخ والنتيجة.",
                        "This is the app's own certificate for completing a level, not an official qualification. Anyone with the code can check it and see the name, level, date and score."))
            }
            ForEach(levels) { level in
                Section(LfE("المستوى %@", "Level %@", level.level)) {
                    if let certificate = level.certificate {
                        Text(LfE("مُنحت إلى %@، المعدل %@٪", "Awarded to %@, average %@%", certificate.name, "\(certificate.average)"))
                        Text(LfE("رمز التحقق: %@", "Verification code: %@", certificate.code)).textSelection(.enabled)
                        if let url = LearningService.certificateURL(certificate.code) { ShareLink(LE("شارك الشهادة", "Share certificate"), item: url) }
                    } else if level.ready {
                        Button(LE("أصدر الشهادة", "Issue certificate")) { Task { await issue(level.level) } }.disabled(busy || name.trimmingCharacters(in: .whitespaces).count < 2)
                    } else {
                        ProgressView(value: min(1, Double(level.passed) / Double(max(1, level.needed)))) { Text(LfE("أنهيت %@ من %@ درسًا", "%@ of %@ lessons finished", "\(level.passed)", "\(level.needed)")) }
                    }
                }
            }
        }
        .diagnosticsScreen("Certificates")
        .navigationTitle(LE("شهاداتي", "My certificates"))
        .task {
            if name.isEmpty { name = session.displayName }
            _ = await container.progressSyncService.pushIfStale()
            await load()
        }
    }

    private func load() async {
        switch await LearningService.shared.certificates() {
        case .success(let value): levels = value; problem = nil
        case .failure(let error): problem = error.message
        }
    }

    private func issue(_ level: String) async {
        busy = true
        defer { busy = false }
        switch await LearningService.shared.issueCertificate(level: level, name: name) {
        case .success:
            FeedbackSoundEngine.shared.play(.milestone)
            AccessibilityNotification.Announcement(LE("صدرت شهادتك. مبارك!", "Your certificate is ready. Congratulations!")).post()
            await load()
        case .failure(let error): problem = error.message
        }
    }
}

/// Real numbers only: words truly mastered, words slipping away, and when the next level comes at this pace.
struct HonestBoardView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @State private var board: ProgressForecast.Board?
    @State private var courses: [CourseProgress] = []
    @State private var fading: [ReviewCard] = []
    @State private var proof: Proof?

    var body: some View {
        List {
            if let board {
                if let proof { ProofSection(proof: proof) }
                Section(LE("كلماتك", "Your words")) {
                    LabeledContent(LE("متقنة: تتذكرها بعد ثلاثة أسابيع", "Mastered: remembered after three weeks"), value: "\(board.mastered)")
                    LabeledContent(LE("قيد التعلّم", "Still learning"), value: "\(board.learning)")
                    LabeledContent(LE("متعثرة: نسيتها مرتين أو أكثر", "Shaky: forgotten twice or more"), value: "\(board.shaky)")
                }
                Section(LE("ما ثبت من الدورات", "What stayed from the courses")) {
                    ForEach(courses.filter { CourseProgress.checked.contains($0.kind) }) { course in LabeledContent(course.kind.courseTitle, value: course.summary) }
                }
                Section(LE("المستوى التالي", "Next level")) {
                    LabeledContent(LE("دروس باقية في مستواك", "Lessons left at your level"), value: "\(board.lessonsLeft)")
                    LabeledContent(LE("سرعتك الآن", "Your pace now"), value: LfE("%@ درس في الأسبوع", "%@ lessons a week", String(format: "%.1f", board.lessonsPerWeek)))
                    if let date = board.nextLevelDate {
                        Text(LfE("إن واصلت بهذه السرعة تنهي دروس مستواك قرابة %@.", "At this pace you finish this level's lessons around %@.", date.formatted(date: .long, time: .omitted))).font(.headline)
                    } else if board.lessonsLeft == 0 {
                        Text(LE("أنهيت دروس مستواك. مشروعه واختباره يدخلان في أيامك، ثم تنتقل.", "You finished this level's lessons. Its project and test join your days, and then you move up.")).font(.headline)
                    } else {
                        Text(LE("لا أستطيع توقع موعد بصدق حتى تنهي ثلاثة دروس على الأقل خلال أربعة أسابيع.", "I can't give you an honest date until you finish at least three lessons in four weeks."))
                    }
                }
                Section {
                    if fading.isEmpty { Text(LE("لا كلمات مهددة بالنسيان في الأيام الثلاثة القادمة.", "No words at risk of being forgotten in the next three days.")) }
                    ForEach(fading.prefix(20)) { card in WordRow(english: card.word.english, arabic: card.word.arabic, example: card.word.example) }
                    if !fading.isEmpty {
                        Button(LE("راجعها الآن قبل أن تنساها", "Review them now, before you forget"), systemImage: "arrow.triangle.2.circlepath") {
                            Task {
                                await container.bringForward(fading)
                                FeedbackSoundEngine.shared.play(.saved)
                                AccessibilityNotification.Announcement(LE("أُضيفت إلى مراجعة اليوم", "Added to today's review")).post()
                                await load()
                            }
                        }
                    }
                } header: { Text(LE("على وشك أن تُنسى", "About to be forgotten")) }
            } else { ProgressView(LE("جارٍ الحساب", "Working it out")) }
        }
        .diagnosticsScreen("Board")
        .navigationTitle(LE("أين أنا بصدق؟", "Where am I, honestly?"))
        .task { await load() }
    }

    private func load() async {
        let cards = await container.vocabularyRepository.allCards()
        let progress = await container.progressRepository.snapshot()
        let course = (try? await container.courseRepository.catalog())?.levels.first { $0.level == session.selectedLevel }
        board = ProgressForecast.board(cards: cards, course: course, progress: progress)
        fading = ProgressForecast.fading(cards)
        proof = Proof.make(cards: cards, progress: progress, mistakes: await container.learningMemoryRepository.snapshot().mistakes)
        courses = await CourseProgress.all(level: nil, states: progress.knowledgeStates)
    }
}

extension AppContainer {
    /// Makes these cards due today without touching what is known about them.
    func bringForward(_ cards: [ReviewCard]) async {
        let ids = Set(cards.map(\.id))
        await vocabularyRepository.replace(with: await vocabularyRepository.allCards().map { card in
            guard ids.contains(card.id) else { return card }
            var card = card
            card.dueDate = min(card.dueDate, .now)
            return card
        })
    }
}

/// Whether English is being learned, and not only lessons finished.
private struct ProofSection: View {
    let proof: Proof
    @ObservedObject private var coach = CoachGuideStore.shared

    var body: some View {
        Section {
            ForEach(proof.kept) { share in
                LabeledContent(LfE("ما بقي بعد %@ يومًا", "Still there after %@ days", "\(share.id)"), value: value(share))
            }
            LabeledContent(LE("قواعد استعملتها في جمل لم ترها من قبل", "Rules used in sentences you had never seen"), value: value(proof.fresh))
            LabeledContent(LE("كلمات تعرفها حين تراها أو تسمعها", "Words you know when you see or hear them"), value: "\(proof.recognised)")
            LabeledContent(LE("كلمات كتبتها أو استعملتها وحدك", "Words you wrote or used by yourself"), value: "\(proof.produced)")
            if proof.mistakesFound > 0 { LabeledContent(LE("أخطاء متكررة انتهت", "Repeated mistakes that ended"), value: LfE("%@ من %@", "%@ of %@", "\(proof.mistakesSolved)", "\(proof.mistakesFound)")) }
            if let record = coach.guide?.record, record.closed + record.open > 0 {
                LabeledContent(LE("أسباب عالجها مدرّبك", "Causes your coach has dealt with"), value: LfE("%@ من %@", "%@ of %@", "\(record.closed)", "\(record.closed + record.open)"))
            }
            if let memory = proof.memory { Text(memoryText(memory)) }
            LabeledContent(LE("ساعات الدراسة", "Hours of study"), value: "\(proof.hours)")
        } header: {
            Text(LE("هل يثبت ما تتعلمه؟", "Does what you learn stay?"))
        } footer: {
            Text(LE("تُحسب من أسئلة عادت إليك بعد أيام، لا من يوم التعلّم نفسه. ولا نعرض نسبة قبل ثماني إجابات.", "Worked out from questions that came back days later, not from the day of learning. No percentage is shown before eight answers."))
        }
    }

    private func memoryText(_ factor: Double) -> String {
        if factor >= 1.08 { return LfE("تنسى أبطأ من المتوقع، فباعدنا مراجعاتك %@٪.", "You forget more slowly than expected, so your reviews are %@% further apart.", "\(Int(((factor - 1) * 100).rounded()))") }
        if factor <= 0.93 { return LfE("تنسى أسرع من المتوقع، فقرّبنا مراجعاتك %@٪.", "You forget faster than expected, so your reviews are %@% closer together.", "\(Int(((1 - factor) * 100).rounded()))") }
        return LE("ذاكرتك قريبة من المتوقع، ومواعيد مراجعتك مناسبة لك.", "Your memory is close to what was expected, and your review dates suit you.")
    }

    private func value(_ share: Proof.Share) -> String { share.isEnough ? "\(share.percent)%" : LE("بيانات قليلة", "Not enough data") }
}
