import SwiftUI

/// Which step the day opens on. Nil: the page that says what comes next.
struct DayFlow: Identifiable {
    let id = UUID()
    let step: DayStep?
}

/// Leads the learner through the day: one step, then the next, without going back to any menu.
struct DayFlowView: View {
    @State private var path: [DayStep]
    @Environment(\.dismiss) private var dismiss

    /// Opened from a shortcut or right after the first questions: the step opens by itself once the day is ready.
    private let opensAtOnce: Bool

    init(first: DayStep?, opensAtOnce: Bool = false) {
        _path = State(initialValue: first.map { [$0] } ?? [])
        self.opensAtOnce = opensAtOnce
    }

    var body: some View {
        NavigationStack(path: $path) {
            DayBetweenView(opensAtOnce: opensAtOnce, open: { path = [$0] }, close: { dismiss() })
                .navigationDestination(for: DayStep.self) { step in
                    DayStepScreen(step: step) { next in path = next.map { [$0] } ?? [] }.id(step.id)
                }
        }
        .onAppear {
            DayPlanStore.shared.isOpen = true
            DayPlanStore.shared.enter(path.last)
        }
        .onChange(of: path) { _, path in DayPlanStore.shared.enter(path.last) }
        .onDisappear {
            DayPlanStore.shared.enter(nil)
            DayPlanStore.shared.isOpen = false
        }
    }
}

/// Between two steps: what comes next and why, a rest, or the end of the day.
private struct DayBetweenView: View {
    let opensAtOnce: Bool
    let open: (DayStep) -> Void
    let close: () -> Void
    @EnvironmentObject private var container: AppContainer
    @ObservedObject private var store = DayPlanStore.shared
    @State private var busy = false
    @State private var opened = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let plan = store.plan, plan.steps.isEmpty {
                    RestDayCard()
                } else if let plan = store.plan {
                    switch plan.place {
                    case .step(let step): next(step, plan)
                    case .rest(let minutes, let block): DayRestView(minutes: minutes) { store.endRest(block) }
                    case .finished:
                        CelebrationView(systemImage: "trophy.fill", tint: AppTheme.success, size: 96).frame(maxWidth: .infinity)
                        DayEndCard(plan: plan, open: open)
                        PrimaryButton(title: LE("إنهاء", "Finish"), systemImage: "checkmark", action: close).accessibilityIdentifier("day.close")
                    }
                } else {
                    ProgressView(LE("نجهّز يومك", "Preparing your day")).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("DayBetween")
        .navigationTitle(LE("يومك", "Your day"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(LE("إغلاق", "Close"), action: close) } }
        .onAppear {
            Task {
                await store.refresh(container)
                guard opensAtOnce, !opened, case .step(let step) = store.plan?.place else { return }
                opened = true
                open(step)
            }
        }
        .accessibilityAction(.escape, close)
    }

    @ViewBuilder
    private func next(_ step: DayStep, _ plan: DayPlan) -> some View {
        if store.isOverTime {
            let spent = Int(store.studied.rounded())
            InfoCard(title: LE("أتممت وقتك اليوم", "Your time for today is complete"), systemImage: "clock.badge.checkmark", tint: AppTheme.success) {
                Text(LfE("درست فعليًا %@. ما بقي ليس مطلوبًا اليوم، ويعود إليك إن احتجته.", "You really studied for %@. The rest isn't needed today, and comes back if you need it.", LE(ArabicCount.minutes(spent), "\(spent) minutes")))
                Button(LE("يكفيني اليوم", "That's enough for today")) { store.stop() }.buttonStyle(.borderedProminent).frame(minHeight: 44).accessibilityIdentifier("day.enough")
            }
        }
        AccessibleProgressView(title: LfE("الخطوة %@ من %@", "Step %@ of %@", "\(plan.number(of: step))", "\(plan.steps.count)"), value: plan.progress)
        InfoCard(title: step.item.kind.title, systemImage: step.item.kind.icon) {
            Text(LE(step.item.titleAr, step.item.title)).font(.title2.bold())
            Label(LE(ArabicCount.minutes(step.item.minutes), "\(step.item.minutes) minutes"), systemImage: "clock")
            Text(step.reason.text)
        }
        if plan.eased == true {
            Text(LE("خففنا ما بقي من يومك. ويمكنك أن تكتفي بما أنجزته.", "We made the rest of your day lighter. You can also stop here.")).font(.footnote).foregroundStyle(.secondary)
        }
        PrimaryButton(title: LE("ابدأ الخطوة", "Start this step"), systemImage: "play.fill") { open(step) }.accessibilityIdentifier("day.next")
        if step.item.isReplaceable {
            Button { change(step) } label: { Text(LE("غيّر هذه الخطوة", "Change this step")).frame(maxWidth: .infinity, minHeight: AppTheme.minimumTapHeight) }
                .buttonStyle(.bordered)
                .disabled(busy)
                .accessibilityIdentifier("day.change")
        }
        Button(LE("تخطَّها اليوم", "Skip it today")) { store.skip(step) }.frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("day.skip")
    }

    private func change(_ step: DayStep) {
        busy = true
        Task {
            if await store.replace(step, container) == nil { ToastCenter.shared.show(LE("لا بديل مناسبًا لهذه الخطوة الآن.", "There is no good replacement for this step now."), style: .info) }
            busy = false
        }
    }
}

private struct DayRestView: View {
    let minutes: Int
    let end: () -> Void

    var body: some View {
        InfoCard(title: LfE("استرح %@", "Rest for %@", LE(ArabicCount.minutes(minutes), "\(minutes) minutes")), systemImage: "cup.and.saucer.fill", tint: AppTheme.accentTeal) {
            Text(LE("قم من مكانك واشرب ماءً. ننبهك حين تنتهي الاستراحة، ويمكنك إغلاق الصفحة والعودة لاحقًا.",
                    "Stand up and have some water. We tell you when the rest is over, and you can close this page and come back later."))
        }
        .task {
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard !Task.isCancelled else { return }
            FeedbackSoundEngine.shared.play(.info)
            AccessibilityNotification.Announcement(LE("انتهت الاستراحة. نكمل متى شئت.", "The rest is over. We go on when you like.")).post()
        }
        PrimaryButton(title: LE("أكمل الآن", "Go on now"), systemImage: "arrow.forward", action: end).accessibilityIdentifier("day.rested")
    }
}

/// One step of the day: its reason at the top, its own screen, and "Next" once it is done.
private struct DayStepScreen: View {
    let step: DayStep
    let go: (DayStep?) -> Void
    @EnvironmentObject private var container: AppContainer
    @ObservedObject private var store = DayPlanStore.shared
    @State private var busy = false

    private var isDone: Bool { store.plan?.done.contains(step.id) ?? false }
    /// Nothing in the app can tell when these are over.
    private var asksLearner: Bool { step.item.kind == .exam }

    var body: some View {
        StudyItemScreen(item: step.item, lesson: store.lessons[step.item.id])
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .safeAreaInset(edge: .bottom, spacing: 0) { if isDone || asksLearner { bar } }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !isDone {
                        Menu {
                            if step.item.isReplaceable { Button(LE("غيّر هذه الخطوة", "Change this step"), systemImage: "arrow.triangle.2.circlepath") { change() } }
                            Button(LE("تخطَّها اليوم", "Skip it today"), systemImage: "forward.end") { store.skip(step); next() }
                        } label: {
                            Label(LE("خيارات الخطوة", "Step options"), systemImage: "ellipsis.circle")
                        }
                        .disabled(busy)
                        .accessibilityIdentifier("step.more")
                    }
                }
            }
            .onChange(of: isDone) { _, done in
                guard done else { return }
                store.timed(step)
                AccessibilityNotification.Announcement(LE("اكتملت الخطوة. زر «التالي» أسفل الشاشة.", "Step done. The Next button is at the bottom of the screen.")).post()
            }
    }

    private var header: some View {
        Text(place + " " + step.reason.text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AppTheme.screenPadding)
            .padding(.vertical, 8)
            .background(.bar)
            .accessibilityIdentifier("step.reason")
    }

    private var place: String {
        guard let plan = store.plan, plan.steps.contains(where: { $0.id == step.id }) else { return "" }
        return LfE("الخطوة %@ من %@.", "Step %@ of %@.", "\(plan.number(of: step))", "\(plan.steps.count)")
    }

    private var bar: some View {
        PrimaryButton(title: isDone ? nextTitle : LE("أنهيتها، التالي", "I finished it, next"), systemImage: "arrow.forward") {
            if !isDone { store.finish(step) }
            next()
        }
        .accessibilityIdentifier("step.next")
        .padding(.horizontal, AppTheme.screenPadding)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var nextTitle: String {
        switch store.plan?.place {
        case .step(let step): return LfE("التالي: %@", "Next: %@", step.item.kind.title)
        case .rest: return LE("التالي: استراحة", "Next: a rest")
        case .finished, nil: return LE("التالي: نهاية يومك", "Next: the end of your day")
        }
    }

    private func next() {
        if case .step(let step) = store.plan?.place { go(step) } else { go(nil) }
    }

    private func change() {
        busy = true
        Task {
            if let other = await store.replace(step, container) { go(other) }
            else { ToastCenter.shared.show(LE("لا بديل مناسبًا لهذه الخطوة الآن.", "There is no good replacement for this step now."), style: .info) }
            busy = false
        }
    }
}
