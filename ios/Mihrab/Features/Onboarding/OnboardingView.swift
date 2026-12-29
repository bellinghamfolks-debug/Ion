import SwiftUI
import PrayerKit

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var step = 0
    @State private var showingPicker = false
    @State private var locating = false

    var body: some View {
        NavigationStack {
            ZStack {
                SkyEnvironmentView(sky: SkyModel.representative(stepSky))
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 1.0), value: step)
                LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                VStack(spacing: 24) {
                    Spacer(minLength: 12)
                    Group {
                        switch step {
                        case 0: welcome
                        case 1: locationStep
                        case 2: methodStep
                        default: notificationsStep
                        }
                    }
                    .padding(22)
                    .frame(maxWidth: 520)
                    .background(MihrabPalette.night.opacity(0.86), in: TileShape(notch: 22))
                    .overlay(TileShape(notch: 22).inset(by: 7).stroke(MihrabPalette.gold, lineWidth: 1.2))
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)))
                    .id(step)
                    Spacer()
                    pager
                }
                .padding()
            }
            .environment(\.colorScheme, .dark)
            .tint(MihrabPalette.goldLight)
            .sheet(isPresented: $showingPicker) {
                LocationPickerView { place in
                    var s = model.settings
                    s.location = place
                    s.calculation.method = CalculationMethod.suggested(forCountryCode: place.countryCode)
                    model.settings = s
                    step = 2
                }
            }
        }
    }

    /// The sky behind each step: night, dawn, noon, sunset.
    private var stepSky: Prayer {
        switch step { case 0: return .isha; case 1: return .fajr; case 2: return .dhuhr; default: return .maghrib }
    }

    private var welcome: some View {
        VStack(spacing: 16) {
            ZStack {
                MihrabArch().stroke(MihrabPalette.goldLeaf, lineWidth: 3)
                StarPolygon(points: 8, innerRatio: 0.765).fill(MihrabPalette.goldLeaf).frame(width: 38, height: 38).offset(y: 14)
            }
            .frame(width: 86, height: 110)
            .accessibilityHidden(true)
            Text("app.name").font(Theme.display(46, weight: .bold)).foregroundStyle(MihrabPalette.goldLight)
            Text("onboarding.welcome.title").font(Theme.display(28)).multilineTextAlignment(.center)
            Text("onboarding.welcome.body").font(.body).foregroundStyle(MihrabPalette.textSecondary).multilineTextAlignment(.center)
            Label("onboarding.privacy", systemImage: "lock.shield").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
        }
    }

    private var locationStep: some View {
        VStack(spacing: 16) {
            Medallion(systemName: "location.fill", tint: MihrabPalette.goldLight, size: 76)
            Text("onboarding.location.title").font(Theme.display(26)).multilineTextAlignment(.center)
            Text("onboarding.location.body").foregroundStyle(MihrabPalette.textSecondary).multilineTextAlignment(.center)
            Button {
                Task { await useCurrentLocation() }
            } label: {
                if locating { ProgressView() } else { Label("onboarding.location.auto", systemImage: "location.fill") }
            }
            .buttonStyle(GoldButtonStyle())
            Button("onboarding.location.manual") { showingPicker = true }
                .buttonStyle(PillButtonStyle())
            if let place = model.settings.location {
                Label(place.name, systemImage: "mappin.and.ellipse").font(.headline)
            }
        }
    }

    private var methodStep: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 16) {
            Text("onboarding.method.title").font(Theme.display(26))
            Text("onboarding.method.body").foregroundStyle(MihrabPalette.textSecondary)
            Picker("settings.method", tile: "globe.desk", selection: $model.settings.calculation.method) {
                ForEach(CalculationMethod.allCases) { Text(L10n.t("method.\($0.rawValue)")).tag($0) }
            }
            .pickerStyle(.navigationLink)
            Picker("settings.asr", tile: "sun.min", selection: $model.settings.calculation.asr) {
                ForEach(AsrJuristic.allCases) { Text(L10n.t("asr.\($0.rawValue)")).tag($0) }
            }
            .pickerStyle(.segmented)
            if let m = model.moment {
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Prayer.allCases) { prayer in
                            HStack(spacing: 10) {
                                GlyphView(prayer.glyph, size: 18).foregroundStyle(Theme.accent)
                                Text(prayer.localizedName)
                                Spacer()
                                Text(TimeText.time(m.today.time(for: prayer), zone: m.timeZone, settings: model.settings)).monospacedDigit()
                            }
                        }
                    }
                }
            }
        }
    }

    private var notificationsStep: some View {
        VStack(spacing: 16) {
            Medallion(systemName: "bell", tint: MihrabPalette.goldLight, size: 76)
            Text("onboarding.notifications.title").font(Theme.display(26)).multilineTextAlignment(.center)
            Text("onboarding.notifications.body").foregroundStyle(MihrabPalette.textSecondary).multilineTextAlignment(.center)
            Button("onboarding.notifications.allow") {
                Task {
                    await NotificationService.shared.requestAuthorization()
                    finish()
                }
            }
            .buttonStyle(GoldButtonStyle())
            Button("onboarding.notifications.later") { finish() }
        }
    }

    private var pager: some View {
        HStack {
            if step > 0 {
                Button("common.back") { withAnimation { step -= 1 } }
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    LintelShape().fill(i == step ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(Color.white.opacity(0.3)))
                        .frame(width: i == step ? 22 : 8, height: 8)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: step)
            .accessibilityElement()
            .accessibilityLabel(Text(L10n.t("onboarding.stepOf", step + 1, 4)))
            Spacer()
            if step < 3 {
                Button("common.next") { withAnimation { step += 1 } }
                    .disabled(step == 1 && model.settings.location == nil)
                    .buttonStyle(GoldButtonStyle())
            }
        }
        .foregroundStyle(.white)
    }

    private func useCurrentLocation() async {
        locating = true
        defer { locating = false }
        if !model.location.isAuthorized {
            model.location.requestPermission()
            for _ in 0..<40 where !model.location.isAuthorized && model.location.authorization == .notDetermined {
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        guard let place = await model.location.currentPlace() else {
            showingPicker = true
            return
        }
        var s = model.settings
        s.location = place
        s.calculation.method = CalculationMethod.suggested(forCountryCode: place.countryCode)
        model.settings = s
        withAnimation { step = 2 }
    }

    private func finish() {
        model.hasCompletedOnboarding = true
        Task { await NotificationService.shared.reschedule(settings: model.settings) }
    }
}

/// Manual place selection: offline list of major cities, online search, or coordinates.
struct LocationPickerView: View {
    let onPick: (SavedLocation) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var online: [SavedLocation] = []
    @State private var lat = ""
    @State private var lon = ""
    @State private var locating = false
    @State private var locateFailed = false

    private var filtered: [CityEntry] {
        guard !query.isEmpty else { return CityEntry.all }
        let q = ArabicNormalizer.normalize(query).lowercased()
        return CityEntry.all.filter {
            ArabicNormalizer.normalize($0.nameAr).contains(q) || $0.nameEn.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                PageSection { SearchField(prompt: "location.searchPrompt", text: $query) { Task { online = await model.location.search(query) } } }
                PageSection {
                    Button {
                        Task {
                            locating = true
                            if !model.location.isAuthorized {
                                model.location.requestPermission()
                                // Wait for the answer to the permission prompt.
                                for _ in 0..<40 where !model.location.isAuthorized {
                                    try? await Task.sleep(for: .milliseconds(500))
                                }
                            }
                            let place = await model.location.currentPlace()
                            locating = false
                            if let place { pick(place) } else { locateFailed = true }
                        }
                    } label: {
                        HStack {
                            Label("location.useCurrent", systemImage: "location.fill")
                            Spacer()
                            if locating { ProgressView().accessibilityHidden(true) }
                        }
                    }
                    .disabled(locating)
                    if locateFailed {
                        Text("location.currentFailed").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                    }
                }
                if !online.isEmpty {
                    PageSection("location.searchResults") {
                        ForEach(online, id: \.self) { place in
                            Button(place.name) { pick(place) }
                        }
                    }
                }
                PageSection("location.cities") {
                    ForEach(filtered) { city in
                        Button {
                            pick(city.savedLocation)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(L10n.isArabic ? city.nameAr : city.nameEn)
                                Text(city.tz).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                            }
                        }
                    }
                }
                PageSection("location.coordinates") {
                    TextField(name: "location.latitude", text: $lat).accessibilityLabel(Text("location.latitude")).keyboardType(.numbersAndPunctuation)
                    TextField(name: "location.longitude", text: $lon).accessibilityLabel(Text("location.longitude")).keyboardType(.numbersAndPunctuation)
                    Button("location.useCoordinates") {
                        guard let la = Double(lat), let lo = Double(lon),
                              Coordinates(latitude: la, longitude: lo).isValid else { return }
                        pick(SavedLocation(name: String(format: "%.4f, %.4f", la, lo),
                                           coordinates: Coordinates(latitude: la, longitude: lo),
                                           timeZoneID: TimeZone.current.identifier, countryCode: nil, isAutomatic: false))
                    }
                    .disabled(Double(lat) == nil || Double(lon) == nil)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .mihrabScreen(.home)
            .offlineNotice("offline.citySearch")
            .screenTitle("location.title")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                        .accessibilityIdentifier("location.cancel") // l10n-ignore (UI test identifier)
                }
            }
        }
        .tint(.white)
    }

    private func pick(_ place: SavedLocation) {
        onPick(place)
        dismiss()
    }
}
