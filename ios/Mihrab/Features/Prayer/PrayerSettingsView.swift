import SwiftUI
import UserNotifications
import UIKit
import PrayerKit

struct PrayerSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var showingPicker = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var model = model
        let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        List {
            PageSection("settings.location") {
                row {
                    Label(model.settings.location?.name ?? L10n.t("settings.noLocation"), systemImage: "mappin.and.ellipse")
                    if !typeSize.isAccessibilitySize { Spacer() }
                    Text(model.settings.location?.timeZoneID ?? "").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                }
                Button("settings.changeLocation") { showingPicker = true }
                Button("settings.useCurrentLocation") {
                    Task {
                        model.location.requestPermission()
                        if let place = await model.location.currentPlace() { model.settings.location = place }
                    }
                }
                Toggle("settings.travelMode", tile: "location", isOn: $model.settings.travelMode)
                Text("settings.travelMode.footer").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
            }

            PageSection {
                Picker("settings.method", tile: "globe.desk", selection: $model.settings.calculation.method) {
                    ForEach(CalculationMethod.allCases) { m in
                        VStack(alignment: .leading) {
                            Text(L10n.t("method.\(m.rawValue)")).foregroundStyle(MihrabPalette.textPrimary)
                            Text(describe(m.parameters)).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                        }
                        .tag(m)
                    }
                }
                .pickerStyle(.navigationLink)
                if model.settings.calculation.method == .custom {
                    Stepper(value: $model.settings.calculation.customParameters.fajrAngle, in: 10...22, step: 0.5) {
                        Text(L10n.t("settings.fajrAngle", model.settings.calculation.customParameters.fajrAngle))
                    }
                    Stepper(value: customIshaAngle, in: 10...22, step: 0.5) {
                        Text(L10n.t("settings.ishaAngle", customIshaAngle.wrappedValue))
                    }
                }
                Picker("settings.asr", tile: "sun.min", selection: $model.settings.calculation.asr) {
                    ForEach(AsrJuristic.allCases) { Text(L10n.t("asr.\($0.rawValue)")).tag($0) }
                }
                .wrappingPickers()
                Picker("settings.highLatitude", tile: "snowflake", selection: $model.settings.calculation.highLatitudeRule) {
                    ForEach(HighLatitudeRule.allCases) { Text(L10n.t("highLat.\($0.rawValue)")).tag($0) }
                }
                .wrappingPickers()
            } header: { Text("settings.calculation") } footer: { Text("settings.calculation.footer") }

            PageSection {
                ForEach(Prayer.allCases) { prayer in
                    Stepper(value: adjustment(prayer), in: -30...30) {
                        HStack {
                            Text(prayer.localizedName)
                            Spacer()
                            Text(L10n.t("settings.minutesSigned", adjustment(prayer).wrappedValue)).monospacedDigit()
                        }
                    }
                }
                Stepper(value: $model.settings.calculation.imsakMinutesBeforeFajr, in: 0...30) {
                    Text(L10n.t("settings.imsakMinutes", model.settings.calculation.imsakMinutesBeforeFajr))
                }
            } header: { Text("settings.adjustments") } footer: { Text("settings.adjustments.footer") }

            PageSection {
                Stepper(value: $model.settings.hijriAdjustment, in: -2...2) {
                    Text(L10n.t("settings.hijriAdjustment", model.settings.hijriAdjustment))
                }
            } header: { Text("settings.hijri") } footer: { Text("settings.hijri.footer") }

            PageSection("settings.display") {
                Toggle("settings.showImsak", tile: "moon.haze", isOn: $model.settings.showImsak)
                Toggle("settings.showNight", tile: "moon.stars", isOn: $model.settings.showMidnightAndLastThird)
                Picker("settings.clock", tile: "clock", selection: clock) {
                    Text("settings.clock.system").tag(0)
                    Text("settings.clock.12").tag(12)
                    Text("settings.clock.24").tag(24)
                }
                .wrappingPickers()
                Picker("settings.numerals", tile: "textformat.123", selection: $model.settings.numerals) {
                    ForEach(NumeralStyle.allCases) { Text(L10n.t("numerals.\($0.rawValue)")).tag($0) }
                }
                .wrappingPickers()
            }

        }
        .mihrabScreen(.prayer)
        .screenTitle("prayer.settings")
        .sheet(isPresented: $showingPicker) {
            LocationPickerView { place in model.settings.location = place }
        }
    }

    private var customIshaAngle: Binding<Double> {
        Binding {
            if case .angle(let a) = model.settings.calculation.customParameters.isha { return a }
            return 17
        } set: { model.settings.calculation.customParameters.isha = .angle($0) }
    }

    private var clock: Binding<Int> {
        Binding {
            switch model.settings.use24HourClock { case nil: return 0; case true?: return 24; case false?: return 12 }
        } set: { v in
            model.settings.use24HourClock = v == 0 ? nil : (v == 24)
        }
    }

    private func adjustment(_ p: Prayer) -> Binding<Int> {
        Binding { model.settings.calculation.adjustments[p] } set: { model.settings.calculation.adjustments[p] = $0 }
    }

    private func describe(_ p: MethodParameters) -> String {
        let isha: String
        switch p.isha {
        case .angle(let a): isha = L10n.t("method.desc.ishaAngle", a)
        case .minutesAfterMaghrib(let m, let r): isha = r.map { L10n.t("method.desc.ishaMinutesRamadan", m, $0) } ?? L10n.t("method.desc.ishaMinutes", m)
        }
        return L10n.t("method.desc.fajr", p.fajrAngle) + " • " + isha
    }
}

struct NotificationSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var status: UNAuthorizationStatus = .notDetermined

    var body: some View {
        @Bindable var model = model
        List {
            if status == .denied {
                PageSection {
                    Label("notifications.denied", systemImage: "bell.slash").foregroundStyle(.orange)
                    Button("notifications.openSettings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } else if status == .notDetermined {
                PageSection { Button("onboarding.notifications.allow") { Task { await NotificationService.shared.requestAuthorization(); await refresh() } } }
            }

            PrayerAlarmSection()

            AdhanSection()

            PageSection {
                ForEach(Prayer.allCases) { prayer in
                    NavigationLink(value: Route.prayerAlert(prayer)) {
                        HStack {
                            Label(prayer.localizedName, systemImage: prayer.symbolName)
                            Spacer()
                            Text(model.settings.reminders[prayer].enabled
                                 ? (AdhanLibrary.shared.sound(id: model.settings.reminders[prayer].soundID)?.displayName ?? "")
                                 : L10n.t("common.off"))
                                .foregroundStyle(MihrabPalette.textSecondary)
                        }
                    }
                }
            } header: { Text("notifications.prayers") }

            PageSection("notifications.worship") {
                optionalMinutes("notifications.jumuah", $model.settings.reminders.jumuahMinutesBeforeDhuhr, default: 60)
                Toggle("notifications.kahf", tile: "book", isOn: $model.settings.reminders.kahfOnFriday)
                optionalMinutes("notifications.morningAdhkar", $model.settings.reminders.morningAdhkarMinutesAfterFajr, default: 30)
                optionalMinutes("notifications.eveningAdhkar", $model.settings.reminders.eveningAdhkarMinutesAfterAsr, default: 30)
                Toggle("notifications.lastThird", tile: "moon.stars", isOn: $model.settings.reminders.lastThirdReminder)
                Toggle("notifications.recommendedFasts", tile: "moon", isOn: $model.settings.reminders.recommendedFastReminders)
                Toggle("notifications.mondayThursday", tile: "calendar", isOn: $model.settings.reminders.mondayThursdayReminders)
            }

            PageSection("notifications.ramadan") {
                optionalMinutes("notifications.suhoor", $model.settings.reminders.suhoorMinutesBeforeFajr, default: 45)
                optionalMinutes("notifications.taraweeh", $model.settings.reminders.taraweehMinutesAfterIsha, default: 15)
                Toggle("notifications.qadr", tile: "sparkles", isOn: $model.settings.reminders.laylatAlQadrReminders)
            }
        }
        .mihrabScreen(.prayer)
        .screenTitle("notifications.title")
        .task { await refresh() }
    }

    private func refresh() async {
        status = await NotificationService.shared.authorizationStatus()
    }

    private func optionalMinutes(_ key: LocalizedStringKey, _ value: Binding<Int?>, default d: Int) -> some View {
        VStack(alignment: .leading) {
            Toggle(key, isOn: Binding(get: { value.wrappedValue != nil }, set: { value.wrappedValue = $0 ? d : nil }))
            if let v = value.wrappedValue {
                Stepper(value: Binding(get: { v }, set: { value.wrappedValue = $0 }), in: 5...180, step: 5) {
                    Text(L10n.t("notifications.minutes", v)).font(.footnote)
                }
            }
        }
    }
}

/// The adhan in one place: on or off for all five prayers, whose voice, and a button to hear it.
struct AdhanSection: View {
    @Environment(AppModel.self) private var model
    @AppStorage("adhan.lastVoice") private var lastVoice = ReminderPreferences.defaultAdhanSound
    @AppStorage("adhan.fullInApp") private var fullInApp = true
    @State private var player = FullAdhanPlayer.shared

    private var voices: [AdhanSound] { AdhanLibrary.shared.all.filter { $0.id.hasPrefix("adhan_") } }
    private let five = Prayer.allCases.filter(\.isObligatory)

    private var adhanOn: Bool { five.contains { model.settings.reminders[$0].enabled && model.settings.reminders[$0].soundID.hasPrefix("adhan_") } }

    private var currentVoice: String {
        five.lazy.map { model.settings.reminders[$0].soundID }.first { $0.hasPrefix("adhan_") } ?? lastVoice
    }

    var body: some View {
        PageSection {
            Toggle(isOn: Binding(get: { adhanOn }, set: setAdhan)) {
                Label("adhan.play", systemImage: "speaker.wave.3")
            }
            if adhanOn {
                Picker("adhan.voice", tile: "speaker.wave.3", selection: Binding(get: { currentVoice }, set: setVoice)) {
                    ForEach(voices) { Text($0.displayName).tag($0.id) }
                }
                .wrappingPickers()
                Toggle("adhan.fullInApp", tile: "play.circle", isOn: $fullInApp)
            }
            Button {
                if player.isPlaying { player.stop() }
                else { player.play(soundID: currentVoice, prayerName: nil) }
            } label: {
                Label(LocalizedStringKey(player.isPlaying ? "adhan.stop" : "adhan.listen"),
                      systemImage: player.isPlaying ? "stop.circle" : "play.circle")
            }
        } header: { Text("adhan.title") } footer: { Text("adhan.footer") }
    }

    private func setAdhan(_ on: Bool) {
        var r = model.settings.reminders
        for p in five {
            r[p].enabled = true
            r[p].soundID = on ? currentVoice : "default"
        }
        model.settings.reminders = r
    }

    private func setVoice(_ id: String) {
        lastVoice = id
        var r = model.settings.reminders
        for p in five where r[p].soundID.hasPrefix("adhan_") { r[p].soundID = id }
        model.settings.reminders = r
        AdhanLibrary.shared.stopPreview()
        if let sound = AdhanLibrary.shared.sound(id: id) { AdhanLibrary.shared.preview(sound) }
    }
}

struct PrayerAlertDetail: View {
    let prayer: Prayer
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let binding = Binding<PrayerAlertPreference>(get: { model.settings.reminders[prayer] },
                                                     set: { model.settings.reminders[prayer] = $0 })
        List {
            Toggle("notifications.enabled", tile: "bell", isOn: binding.enabled)
            PageSection("notifications.sound") {
                ForEach(AdhanLibrary.shared.all) { sound in
                    Button {
                        binding.wrappedValue.soundID = sound.id
                        AdhanLibrary.shared.preview(sound)
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(sound.displayName)
                            }
                            Spacer()
                            if binding.wrappedValue.soundID == sound.id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                        }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(binding.wrappedValue.soundID == sound.id ? .isSelected : [])
                }
            }
            PageSection {
                Picker("notifications.preReminder", tile: "timer", selection: Binding(get: { binding.wrappedValue.preReminderMinutes ?? 0 },
                                                                       set: { binding.wrappedValue.preReminderMinutes = $0 == 0 ? nil : $0 })) {
                    Text("common.off").tag(0)
                    ForEach([5, 10, 15, 20, 30, 45, 60], id: \.self) { Text(L10n.t("notifications.minutes", $0)).tag($0) }
                }
                .wrappingPickers()
            }
        }
        .mihrabScreen(.prayer)
        .screenTitle(prayer.localizedName)
        .onDisappear { AdhanLibrary.shared.stopPreview() }
    }
}

/// Prayer alarms: off until switched on here, and off again with the same switch. They ring like
/// the Clock app's alarms, for the prayers chosen, at the time or a few minutes before.
struct PrayerAlarmSection: View {
    @Environment(AppModel.self) private var model
    @State private var center = PrayerAlarmCenter.shared
    @State private var asking = false

    private let before = [5, 10, 15, 20, 30, 45, 60]

    var body: some View {
        PageSection {
            if center.access == .unsupported {
                Label("alarms.unsupported", systemImage: "alarm").foregroundStyle(MihrabPalette.textSecondary)
            } else {
                Toggle(isOn: enabled) { RowLabel("alarms.enable", "alarm") }
                    .disabled(asking)
                    .accessibilityIdentifier("alarms.enable") // l10n-ignore (UI test identifier)
                if center.preferences.enabled && center.access == .denied {
                    Label("alarms.denied", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    Button("notifications.openSettings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                if center.preferences.enabled && center.access == .allowed {
                    ForEach(Prayer.allCases) { prayer in
                        Toggle(isOn: Binding(
                            get: { center.preferences.includes(prayer) },
                            set: { on in
                                if on { center.preferences.prayers.insert(prayer.rawValue) } else { center.preferences.prayers.remove(prayer.rawValue) }
                            })) {
                            Label(prayer.localizedName, systemImage: prayer.symbolName)
                        }
                    }
                    Picker("alarms.when", tile: "clock", selection: $center.preferences.minutesBefore) {
                        Text("alarms.atTime").tag(0)
                        ForEach(before, id: \.self) { Text(L10n.t("alarms.minutesBefore", $0)).tag($0) }
                    }
                    .wrappingPickers()
                    Toggle("alarms.adhanSound", tile: "speaker.wave.2", isOn: $center.preferences.adhanSound)
                    Picker("alarms.snooze", tile: "zzz", selection: Binding(
                        get: { center.preferences.snoozeMinutes ?? 0 },
                        set: { center.preferences.snoozeMinutes = $0 == 0 ? nil : $0 })) {
                        Text("common.off").tag(0)
                        ForEach([5, 10, 15], id: \.self) { Text(L10n.t("alarms.snoozeMinutes", $0)).tag($0) }
                    }
                    .wrappingPickers()
                    if let next = center.next {
                        LabeledContent("alarms.next") {
                            Text(verbatim: "\(next.prayer.localizedName) \(TimeText.time(next.date, zone: model.timeZone, settings: model.settings))")
                        }
                    } else if center.preferences.prayers.isEmpty || center.scheduled == 0 {
                        Text("alarms.none").foregroundStyle(MihrabPalette.textSecondary)
                    }
                    if center.limitReached {
                        Text("alarms.limit").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                    }
                }
            }
        } header: { Text("alarms.section") } footer: { Text("alarms.footer") }
        .onAppear { center.refreshAccess() }
        .onChange(of: center.preferences) { _, _ in model.prayerAlarmsChanged() }
    }

    private var enabled: Binding<Bool> {
        Binding {
            center.preferences.enabled
        } set: { on in
            guard on else {
                center.preferences.enabled = false
                announce(L10n.t("alarms.turnedOff"))
                return
            }
            Task {
                asking = true
                let allowed = center.access == .allowed ? true : await center.requestAccess()
                asking = false
                center.preferences.enabled = allowed
                announce(L10n.t(allowed ? "alarms.turnedOn" : "alarms.denied"))
            }
        }
    }

    private func announce(_ text: String) {
        if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(text) }
    }
}

