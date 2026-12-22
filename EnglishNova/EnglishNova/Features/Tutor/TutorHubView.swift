import SwiftUI

/// Everything to do with the learner's AI tutor and coach, in one place.
struct TutorHubView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE("مدرّسك ومدرّبك", "Your tutor and coach")).font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)

                NavigationLink { LiveTutorCallView() } label: {
                    HeroTile(title: LE("اتصل بمدرّسك الآن", "Call your tutor now"),
                             detail: LE("مكالمة صوتية مباشرة كأنها حقيقية. يعرف مستواك ويتذكّرك، ويمكنك مقاطعته في أي لحظة.",
                                        "A live voice call that feels real. Your tutor knows your level, remembers you, and you can interrupt at any time."),
                             systemImage: "phone.bubble.fill", colors: [AppTheme.brand, AppTheme.brandSecondary])
                }
                .buttonStyle(PressableButtonStyle())

                NavigationLink { CoachAnalysisView() } label: {
                    HeroTile(title: LE("تحليل مدرّبك وخطة أسبوعك", "Your coach's analysis and weekly plan"),
                             detail: LE("مكتوب لك من تقدّمك الحقيقي: أين أنت، وأين تتعثّر، وماذا تفعل كل يوم.",
                                        "Written from your real progress: where you are, where you get stuck, and what to do each day."),
                             systemImage: "sparkles", colors: [AppTheme.accentTeal, AppTheme.brand])
                }
                .buttonStyle(PressableButtonStyle())

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    NavigationLink { TutorView() } label: {
                        SmallTile(title: L("المدرّب النصي"), systemImage: "bubble.left.and.bubble.right.fill", tint: AppTheme.brand)
                    }
                    NavigationLink { VoiceCoachView() } label: {
                        SmallTile(title: L("تدريب المحادثة بالصوت"), systemImage: "waveform.badge.mic", tint: AppTheme.accentTeal)
                    }
                    NavigationLink { DailyEpisodeView() } label: {
                        SmallTile(title: LE("حلقتك اليومية", "Your daily episode"), systemImage: "headphones", tint: AppTheme.brandSecondary)
                    }
                    NavigationLink { StoryAdventureView() } label: {
                        SmallTile(title: LE("قصة تفاعلية", "Interactive story"), systemImage: "theatermasks.fill", tint: AppTheme.gold)
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .diagnosticsScreen("TutorHub")
        .navigationTitle(LE("المدرّس", "Tutor"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A large, colourful entry tile.
struct HeroTile: View {
    let title: String
    let detail: String
    let systemImage: String
    let colors: [Color]

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title3.bold())
                Text(detail).font(.subheadline).opacity(0.92)
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.gradient(colors), in: RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous)
            .strokeBorder(.white.opacity(0.25), lineWidth: 1))
        .shadow(color: colors.first?.opacity(0.35) ?? .clear, radius: 16, x: 0, y: 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A compact entry tile.
struct SmallTile: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(AppTheme.gradient([tint, tint.opacity(0.7)]), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(.primary).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .glassCard()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
