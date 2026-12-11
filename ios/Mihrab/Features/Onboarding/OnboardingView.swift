import SwiftUI
import PrayerKit

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var step = 0
    @State private var showingPicker = false
    @State private var locating = false

    var body: some View {
        NavigationStack {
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
                .frame(maxWidth: 520)
                Spacer()
                pager
            }
            .padding()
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

    private var welcome: some View {
        VStack(spacing: 16) {
            Image(systemName: "moon.stars.fill").font(.system(size: 64)).foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("onboarding.welcome.title").font(.largeTitle.bold()).multilineTextAlignment(.center)
            Text("onboarding.welcome.body").font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Label("onboarding.privacy", systemImage: "lock.shield").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var locationStep: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.circle.fill").font(.system(size: 56)).foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("onboarding.location.title").font(.title.bold()).multilineTextAlignment(.center)
            Text("onboarding.location.body").foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button {
                Task { await useCurrentLocation() }
            } label: {
                if locating { ProgressView() } else { Label("onboarding.location.auto", systemImage: "location.fill") }
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            Button("onboarding.location.manual") { showingPicker = true }
                .buttonStyle(.bordered).controlSize(.large)
            if let place = model.settings.location {
                Label(place.name, systemImage: "mappin.and.ellipse").font(.headline)
            }
        }
    }

    private var methodStep: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 16) {
            Text("onboarding.method.title").font(.title.bold())
            Text("onboarding.method.body").foregroundStyle(.secondary)
            Picker("settings.method", selection: $model.settings.calculation.method) {
                ForEach(CalculationMethod.allCases) { Text(LocalizedStringKey("method.\($0.rawValue)")).tag($0) }
            }
            .pickerStyle(.navigationLink)
            Picker("settings.asr", selection: $model.settings.calculation.asr) {
                ForEach(AsrJuristic.allCases) { Text(LocalizedStringKey("asr.\($0.rawValue)")).tag($0) }
            }
            .pickerStyle(.segmented)
            if let m = model.moment {
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Prayer.allCases) { prayer in
                            HStack {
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
            Image(systemName: "bell.badge.fill").font(.system(size: 56)).foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("onboarding.notifications.title").font(.title.bold()).multilineTextAlignment(.center)
            Text("onboarding.notifications.body").foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("onboarding.notifications.allow") {
                Task {
                    await NotificationService.shared.requestAuthorization()
                    finish()
                }
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            Button("onboarding.notifications.later") { finish() }
        }
    }

    private var pager: some View {
        HStack {
            if step > 0 {
                Button("common.back") { withAnimation { step -= 1 } }
            }
            Spacer()
            Text(verbatim: "\(step + 1) / 4").font(.footnote).foregroundStyle(.secondary)
                .accessibilityLabel(Text(L10n.t("onboarding.stepOf", step + 1, 4)))
            Spacer()
            if step < 3 {
                Button("common.next") { withAnimation { step += 1 } }
                    .disabled(step == 1 && model.settings.location == nil)
                    .buttonStyle(.borderedProminent)
            }
        }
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
                if !online.isEmpty {
                    Section("location.searchResults") {
                        ForEach(online, id: \.self) { place in
                            Button(place.name) { pick(place) }
                        }
                    }
                }
                Section("location.cities") {
                    ForEach(filtered) { city in
                        Button {
                            pick(city.savedLocation)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(L10n.isArabic ? city.nameAr : city.nameEn)
                                Text(city.tz).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("location.coordinates") {
                    TextField("location.latitude", text: $lat).keyboardType(.numbersAndPunctuation)
                    TextField("location.longitude", text: $lon).keyboardType(.numbersAndPunctuation)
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
            .searchable(text: $query, prompt: Text("location.searchPrompt"))
            .onSubmit(of: .search) { Task { online = await model.location.search(query) } }
            .navigationTitle("location.title")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } } }
        }
    }

    private func pick(_ place: SavedLocation) {
        onPick(place)
        dismiss()
    }
}
