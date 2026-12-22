import SwiftUI

/// Calm, high-contrast content card. The title is exposed as a VoiceOver header
/// and the icon is decorative so it never adds noise to the reading order.
struct InfoCard<Content: View>: View {
    let title: String
    let systemImage: String
    var tint: Color = AppTheme.brand
    private let content: Content

    init(title: String, systemImage: String, tint: Color = AppTheme.brand,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(AppTheme.gradient([tint, tint.opacity(0.7)]),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .shadow(color: tint.opacity(0.35), radius: 6, x: 0, y: 3)
                    .accessibilityHidden(true)
                Text(L(title))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard()
        .accessibilityElement(children: .contain)
    }
}
