import SwiftUI
import UIKit
import PrayerKit

/// Reading themes for the mushaf.
enum QuranTheme: String, CaseIterable, Identifiable {
    case ivory, night, manuscript
    var id: String { rawValue }
    var titleKey: String { L10n.t("reader.theme.\(rawValue)") }

    var paper: Color {
        switch self {
        case .ivory: return Color(rgb: 0xFDFAF2)
        case .night: return Color(rgb: 0x0B0F1A)
        case .manuscript: return Color(rgb: 0xF1E4C6)
        }
    }
    var ink: Color {
        switch self {
        case .ivory: return Color(rgb: 0x1B1812)
        case .night: return Color(rgb: 0xECE4D2)
        case .manuscript: return Color(rgb: 0x2B1D0E)
        }
    }
    var secondaryInk: Color { ink.opacity(0.62) }
    var marker: Color {
        switch self {
        case .ivory: return MihrabPalette.goldDeep
        case .night: return MihrabPalette.goldLight
        case .manuscript: return Color(rgb: 0x9A3B1E) // red-brown rubrication, as in manuscripts
        }
    }
    var illumination: Color {
        switch self {
        case .ivory: return MihrabPalette.emerald
        case .night: return MihrabPalette.lapisDeep
        case .manuscript: return Color(rgb: 0x1F3F6E)
        }
    }
    var scheme: ColorScheme { self == .night ? .dark : .light }
}

/// The page surface: plain paper, night, or aged manuscript paper with an illuminated border.
struct MushafPaper: View {
    let theme: QuranTheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { geo in
            ZStack {
                theme.paper
                if theme == .manuscript && !reduceTransparency {
                    theme.paper
                        .colorEffect(ShaderLibrary.manuscriptPaper(.float2(geo.size), .float(1)))
                    IlluminatedBorder().padding(8)
                } else if theme == .night {
                    RadialGradient(colors: [Color(rgb: 0x16203A).opacity(0.7), .clear], center: .top, startRadius: 0, endRadius: geo.size.height * 0.7)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Double gold rules with corner rosettes, like the frame of an illuminated page.
struct IlluminatedBorder: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).strokeBorder(MihrabPalette.goldDeep.opacity(0.75), lineWidth: 1.6)
            RoundedRectangle(cornerRadius: 3).strokeBorder(MihrabPalette.goldDeep.opacity(0.45), lineWidth: 0.6).padding(5)
            GeometryReader { geo in
                ForEach(0..<4, id: \.self) { i in
                    StarPolygon(points: 8, innerRatio: 0.6)
                        .fill(MihrabPalette.goldLeaf)
                        .frame(width: 14, height: 14)
                        .position(x: i % 2 == 0 ? 2 : geo.size.width - 2, y: i < 2 ? 2 : geo.size.height - 2)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// An illuminated surah title: a cartouche on a coloured ground with gold rules, the name in
/// calligraphy, and side medallions with the number of ayahs and the place of revelation.
struct IlluminatedSurahHeader: View {
    let surah: Surah
    let theme: QuranTheme

    var body: some View {
        VStack(spacing: 6) {
            OrnamentBand(color: MihrabPalette.gold, height: 8).padding(.horizontal, 6)
            HStack(spacing: 8) {
                medallion(top: TimeText.arabicDigits(surah.ayahCount), bottom: L10n.t("reader.ayahs"))
                ZStack {
                    Cartouche().fill(LinearGradient(colors: [theme.illumination, theme.illumination.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                    Cartouche().stroke(MihrabPalette.goldLeaf, lineWidth: 2)
                    Cartouche(inset: 5).stroke(MihrabPalette.goldLight.opacity(0.7), lineWidth: 0.7)
                    GeometricPattern(cell: 22, lineWidth: 0.5, color: MihrabPalette.goldLight, opacity: 0.18)
                        .clipShape(Cartouche(inset: 6))
                    Text(verbatim: "سُورَةُ \(surah.nameArabic)")
                        .font(FontRegistry.calligraphy(size: 26, relativeTo: .title))
                        .foregroundStyle(MihrabPalette.goldLight)
                        .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 34)
                }
                .frame(height: 58)
                medallion(top: surah.isMeccan ? "مكية" : "مدنية", bottom: TimeText.arabicDigits(surah.id))
            }
            .environment(\.layoutDirection, .rightToLeft)
            OrnamentBand(color: MihrabPalette.gold, height: 8).padding(.horizontal, 6)
            if !L10n.isArabic {
                Text(verbatim: "\(surah.nameTransliterated) · \(surah.nameTranslated)").font(.caption).foregroundStyle(theme.secondaryInk)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.t("reader.surahHeader", surah.localizedName, surah.ayahCount)))
        .accessibilityAddTraits(.isHeader)
    }

    private func medallion(top: String, bottom: String) -> some View {
        ZStack {
            StarPolygon(points: 8, innerRatio: 0.8).fill(theme.illumination)
            StarPolygon(points: 8, innerRatio: 0.8).stroke(MihrabPalette.goldLeaf, lineWidth: 1.4)
            VStack(spacing: 0) {
                Text(verbatim: top).font(.system(size: 11, weight: .semibold, design: .serif))
                Text(verbatim: bottom).font(.system(size: 8, weight: .medium, design: .serif)).opacity(0.85)
            }
            .foregroundStyle(MihrabPalette.goldLight)
            .minimumScaleFactor(0.6)
            .padding(6)
        }
        .frame(width: 50, height: 50)
    }
}

/// The basmala in calligraphy between two gold ornaments.
struct BasmalaOrnament: View {
    let theme: QuranTheme
    let scale: Double

    var body: some View {
        HStack(spacing: 10) {
            ornament
            Text(verbatim: "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ")
                .font(FontRegistry.quran(scale: scale))
                .foregroundStyle(theme.ink)
                .lineLimit(1).minimumScaleFactor(0.5)
            ornament
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("quran.basmala"))
    }

    private var ornament: some View {
        HStack(spacing: 3) {
            Circle().fill(theme.marker.opacity(0.6)).frame(width: 3, height: 3)
            StarPolygon(points: 8, innerRatio: 0.55).fill(theme.marker).frame(width: 10, height: 10)
            Circle().fill(theme.marker.opacity(0.6)).frame(width: 3, height: 3)
        }
        .accessibilityHidden(true)
    }
}

extension TimeText {
    static func arabicDigits(_ n: Int) -> String {
        String(String(n).map { c -> Character in
            guard let d = c.wholeNumberValue else { return c }
            return Character(UnicodeScalar(0x0660 + d)!)
        })
    }
}

// MARK: - Page turning

/// Mushaf pages turned with a real page curl (right-to-left, spine on the right).
/// With Reduce Motion the pages slide instead.
struct MushafPager: UIViewControllerRepresentable {
    @Binding var page: Int
    let pageCount: Int
    let makePage: (Int) -> AnyView

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let curl = !UIAccessibility.isReduceMotionEnabled
        let pvc = UIPageViewController(transitionStyle: curl ? .pageCurl : .scroll,
                                       navigationOrientation: .horizontal,
                                       options: curl ? [.spineLocation: UIPageViewController.SpineLocation.max.rawValue] : nil)
        pvc.view.semanticContentAttribute = .forceRightToLeft
        pvc.dataSource = context.coordinator
        pvc.delegate = context.coordinator
        pvc.isDoubleSided = false
        pvc.view.backgroundColor = .clear
        pvc.setViewControllers([context.coordinator.controller(for: page)], direction: .forward, animated: false)
        return pvc
    }

    func updateUIViewController(_ pvc: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        if let current = pvc.viewControllers?.first as? PageHost, current.page != page {
            let forward = page > current.page
            let next = context.coordinator.controller(for: page)
            pvc.setViewControllers([next], direction: forward ? .forward : .reverse, animated: true) { _ in
                // After the page-turn buttons VoiceOver goes on to the new page.
                if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .screenChanged, argument: next.view) }
            }
        }
    }

    final class PageHost: UIHostingController<AnyView> {
        var page = 1
    }

    @MainActor
    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: MushafPager
        init(_ parent: MushafPager) { self.parent = parent }

        func controller(for page: Int) -> PageHost {
            let host = PageHost(rootView: parent.makePage(page))
            host.page = page
            host.view.backgroundColor = .clear
            return host
        }

        // Forward is the next page (to the left in a right-to-left book).
        func pageViewController(_ pvc: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? {
            guard let p = (vc as? PageHost)?.page, p < parent.pageCount else { return nil }
            return controller(for: p + 1)
        }

        func pageViewController(_ pvc: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? {
            guard let p = (vc as? PageHost)?.page, p > 1 else { return nil }
            return controller(for: p - 1)
        }

        func pageViewController(_ pvc: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            guard completed, let p = (pvc.viewControllers?.first as? PageHost)?.page else { return }
            parent.page = p
            Haptics.tap()
        }
    }
}
