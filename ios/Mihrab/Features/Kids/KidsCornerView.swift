import SwiftUI
import SwiftData
import PrayerKit

/// A quiet corner for children: learn wudu and prayer step by step, and hear short surahs from a
/// teacher's recitation that leaves room to repeat. Nothing here leaves the app or asks for anything.
struct KidsCornerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query private var logs: [RoutineLog]

    /// From the easiest: al-Fatihah, then the last surahs of the mushaf backwards.
    private let surahs = [1, 114, 113, 112, 111, 110, 109, 108, 107, 106, 105]

    var body: some View {
        let guides = ContentRepository.guides.guides.filter { $0.kids == true }
        let heard = logs.first { $0.guide == "kidsSurahs" }?.items ?? []
        let stars = guides.reduce(heard.count) { n, g in n + (logs.first { $0.guide == g.id }?.items.count ?? 0) }
        ScrollView {
            VStack(spacing: 20) {
                KidsHeader(stars: stars)
                ForEach(guides) { g in
                    let done = logs.first { $0.guide == g.id }?.items.count ?? 0
                    NavigationLink(value: Route.guide(g.id)) {
                        HStack(spacing: 16) {
                            Image(systemName: g.id == "kidsWudu" ? "drop.fill" : "figure.stand").font(.system(size: 34)).foregroundStyle(MihrabPalette.ink)
                                .frame(width: 76, height: 76)
                                .background(StarPolygon(points: 8, innerRatio: 0.86).fill(g.id == "kidsWudu" ? AnyShapeStyle(MihrabPalette.turquoise.opacity(0.75)) : AnyShapeStyle(MihrabPalette.goldLeaf)))
                            VStack(alignment: .leading, spacing: 6) {
                                Text(verbatim: g.title.text).font(Theme.display(24)).foregroundStyle(MihrabPalette.textPrimary)
                                Text(L10n.t("guide.progress", done, g.tickableItems.count)).foregroundStyle(MihrabPalette.textSecondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(MihrabPalette.gold.opacity(0.5), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
                SectionTitle(key: "kids.surahs", systemImage: "book")
                Text("kids.surahsHint").font(.callout).foregroundStyle(MihrabPalette.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                    ForEach(surahs.compactMap { id in model.content.quran?.surahs.first { $0.id == id } }) { s in
                        let playing = model.audio.isPlaying && model.audio.current?.surah == s.id
                        Button { playing ? model.audio.stop() : listen(s) } label: {
                            VStack(spacing: 8) {
                                Text(verbatim: s.localizedName).font(L10n.isArabic ? FontRegistry.calligraphy(size: 30) : Theme.title).foregroundStyle(MihrabPalette.textPrimary)
                                HStack(spacing: 8) {
                                    Image(systemName: playing ? "stop.fill" : "play.fill")
                                    if heard.contains(String(s.id)) { StarPolygon(points: 5, innerRatio: 0.45).fill(MihrabPalette.goldLeaf).frame(width: 22, height: 22) }
                                }
                                .foregroundStyle(MihrabPalette.goldAdaptive)
                            }
                            .frame(maxWidth: .infinity, minHeight: 104)
                            .background(playing ? AnyShapeStyle(MihrabPalette.gold.opacity(0.2)) : AnyShapeStyle(MihrabPalette.surface), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: s.localizedName))
                        .accessibilityValue(Text(heard.contains(String(s.id)) ? "kids.heard" : "kids.notHeard"))
                        .accessibilityHint(Text(playing ? "audio.stop" : "kids.listenHint"))
                    }
                }
            }
            .padding()
        }
        .mihrabScreen(.worship)
        .offlineNotice("offline.recitation")
        .navigationTitle("kids.title")
        .trackScreen("kids")
        .onDisappear { model.audio.stop() }
    }

    /// The teacher's recitation (each ayah, then children repeating) when the catalogue has it.
    private func listen(_ s: Surah) {
        guard let reciter = model.repository.reciters.first(where: { $0.id == "husary_muallim" }) ?? model.reciter else { return }
        model.audio.play(surah: s.id, from: 1, to: s.ayahCount, reciter: reciter)
        let log = logs.first { $0.guide == "kidsSurahs" } ?? {
            let new = RoutineLog(dayKey: "", guide: "kidsSurahs")
            context.insert(new)
            return new
        }()
        log.items.insert(String(s.id))
        try? context.save()
    }
}

private struct KidsHeader: View {
    let stars: Int

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(rgb: 0x2B4C9B), Color(rgb: 0x6E7FC4), Color(rgb: 0xF3C98B)], startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                for i in 0..<16 {
                    let x = size.width * CGFloat((i * 53) % 100) / 100, y = size.height * 0.6 * CGFloat((i * 37) % 100) / 100
                    let r: CGFloat = 5 + CGFloat(i % 4) * 2
                    ctx.fill(StarPolygon(points: 5, innerRatio: 0.45).path(in: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.35 + Double(i % 3) * 0.2)))
                }
            }
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    StarPolygon(points: 5, innerRatio: 0.45).fill(MihrabPalette.goldLeaf).frame(width: 40, height: 40)
                    Text(verbatim: "\(stars)").font(.system(size: 44, weight: .bold, design: .rounded)).foregroundStyle(.white)
                }
                Text("kids.stars").font(.headline).foregroundStyle(.white)
            }
            .shadow(color: .black.opacity(0.4), radius: 5)
            .padding(.bottom, 22)
        }
        .frame(minHeight: 170)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.t("kids.starsA11y", stars)))
    }
}
