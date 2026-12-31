import SwiftUI

/// What the coach says today, on the Today tab. One element, and everything else is behind it.
struct CoachCard: View {
    @ObservedObject private var coach = CoachGuideStore.shared

    var body: some View {
        if let guide = coach.current {
            NavigationLink { CoachFileView() } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "person.crop.circle.badge.checkmark").font(.title2).foregroundStyle(AppTheme.accentTeal).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(LE("مدرّبك يقول لك", "Your coach says")).font(.headline)
                        Text(guide.message).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .background(AppTheme.cardSurface, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityHint(LE("يفتح ما يعرفه مدرّبك عنك", "Opens what your coach knows about you"))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("today.coach")
        }
    }
}

/// Everything the coach worked out about the learner, in plain words, and a place to tell the coach something.
struct CoachFileView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var account: AccountService
    @ObservedObject private var coach = CoachGuideStore.shared
    @State private var text = ""
    @State private var sending = false

    var body: some View {
        List {
            Section {
                if let guide = coach.guide {
                    Text(guide.message).font(.headline)
                } else {
                    Text(account.isAuthenticated
                         ? LE("مدرّبك يقرأ نتائجك بعد أيام من الدراسة، ثم يكتب لك هنا سبب أخطائك وما يفعله لأجلها. واصل يومك، والباقي عليه.",
                              "Your coach reads your results after a few days of study, then tells you here why your mistakes happen and what to do about them. Go on with your days; the rest is the coach's work.")
                         : CoachService.message(for: .signedOut))
                }
                if coach.isStudying { ProgressView(LE("مدرّبك يقرأ نتائجك…", "Your coach is reading your results…")) }
            }
            tellSection
            if let guide = coach.guide { known(guide) }
        }
        .diagnosticsScreen("Coach")
        .navigationTitle(LE("مدرّبك", "Your coach"))
        .task { await coach.follow(container) }
    }

    private var tellSection: some View {
        Section {
            TextField(LE("مثال: عندي مقابلة عمل يوم الخميس", "For example: I have a job interview on Thursday"), text: $text, axis: .vertical)
                .lineLimit(2...6)
                .accessibilityLabel(LE("رسالتك إلى مدرّبك", "Your message to your coach"))
                .accessibilityIdentifier("coach.text")
            Button { send() } label: {
                if sending { ProgressView(LE("تُرسل…", "Sending…")) } else { Text(LE("أخبر مدرّبك", "Tell your coach")) }
            }
            .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
            .accessibilityIdentifier("coach.send")
            if let problem = coach.problem { Text(problem) }
        } header: {
            Text(LE("أخبر مدرّبك", "Tell your coach"))
        } footer: {
            Text(LE("هدفك، أو موعد يهمك، أو ما يصعب عليك، أو ما تحب. يبني عليه أيامك القادمة.", "Your goal, a date that matters, what is hard, or what you like. Your next days are built on it."))
        }
    }

    @ViewBuilder
    private func known(_ guide: CoachGuide) -> some View {
        if !guide.causes.isEmpty {
            Section(LE("سبب أخطائك", "Why your mistakes happen")) {
                ForEach(guide.causes) { cause in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(cause.title + status(cause.status)).font(.headline)
                        Text(cause.cause)
                        Text(LfE("العلاج: %@", "The cure: %@", cause.how)).fontWeight(.semibold)
                    }
                    .accessibilityElement(children: .combine)
                    if !cause.evidence.isEmpty {
                        DisclosureGroup(LE("من إجاباتك", "From your answers")) {
                            ForEach(cause.evidence, id: \.self) { SpokenEnglish($0.replacingOccurrences(of: "→", with: LE("، والصحيح:", ", right:"))) }
                        }
                    }
                }
            }
        }
        if let week = guide.week, !week.report.isEmpty {
            Section(LE("أسبوعك", "Your week")) {
                Text(week.report)
                ForEach(week.wins, id: \.self) { Label($0, systemImage: "checkmark") }
                if !week.next.isEmpty { Text(week.next).fontWeight(.semibold) }
            }
        }
        if !(guide.sets ?? []).isEmpty || !(guide.texts ?? []).isEmpty {
            Section {
                ForEach(guide.sets ?? []) { set in
                    NavigationLink { MadeSetView(set: set) } label: { Text(set.titleAr + (set.finished == true ? LE("، أتقنته", ", mastered") : "")) }
                }
                ForEach(guide.texts ?? []) { text in NavigationLink { PieceView(piece: text.library, domain: .reading) } label: { Text(text.piece.titleAr) } }
            } header: {
                Text(LE("كتبه لك", "Written for you"))
            } footer: {
                Text(LE("تدخل في أيامك وحدها، ولا تحتاج إلى فتحها من هنا.", "They join your days by themselves; you don't need to open them here."))
            }
        }
        if let said = guide.said, !said.isEmpty {
            Section(LE("ما قلته له", "What you told your coach")) {
                ForEach(said, id: \.self) { line in
                    Text(line)
                        .swipeActions { Button(LE("احذف", "Delete"), role: .destructive) { Task { await coach.takeBack(line, container) } } }
                }
            }
        }
    }

    private func status(_ value: String) -> String {
        switch value {
        case "better": return LE("، يتحسن", ", improving")
        case "solved": return LE("، انتهى", ", solved")
        default: return ""
        }
    }

    private func send() {
        sending = true
        Task {
            if await coach.tell(text, container) {
                text = ""
                AccessibilityNotification.Announcement(LE("وصلت رسالتك إلى مدرّبك، وسيبني عليها أيامك القادمة.", "Your coach has your message and will build your next days on it.")).post()
                sending = false
                await coach.follow(container)
            } else if let problem = coach.problem {
                AccessibilityNotification.Announcement(problem).post()
            }
            sending = false
        }
    }
}

/// Practice the coach wrote for one cause of the learner's mistakes.
struct MadeSetView: View {
    let set: CoachGuide.MadeSet
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CourseHeader(title: set.title, titleAr: set.titleAr, level: set.level)
                if !set.explain.isEmpty { InfoCard(title: LE("لماذا هذا التدريب؟", "Why this practice?"), systemImage: "lightbulb.fill") { SpokenEnglish(set.explain) } }
                ProduceBlock(tasks: set.tasks, source: set.titleAr) { score in
                    Task {
                        await container.finishedLibrary(set.id, title: set.titleAr, domain: set.skill == "writing" ? .writing : .grammar, level: set.level, score: score, minutes: max(6, set.tasks.count))
                        await CoachGuideStore.shared.finished(set.id, score: score, container)
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("MadeSet")
        .navigationBarTitleDisplayMode(.inline)
    }
}
