import SwiftUI
import SwiftData
import PrayerKit

struct GroupInfo: Decodable, Sendable, Equatable {
    struct Member: Decodable, Identifiable, Hashable, Sendable {
        let id: String
        let name: String
        let isMe: Bool
        let day: String?
        let prayers: Int?
        let pages: Int?
        let done: Int
    }
    struct Juz: Decodable, Identifiable, Hashable, Sendable {
        var id: Int { number }
        let number: Int
        let member: String?
        let done: Bool
    }
    let code: String
    let kind: String
    let title: String
    let memberCount: Int
    let isMember: Bool
    let isOwner: Bool
    let round: Int
    let members: [Member]
    let juz: [Juz]

    var me: Member? { members.first(where: \.isMe) }
    var isFamily: Bool { kind == "family" }
}

/// The groups this phone belongs to. A group is joined by its code; there are no accounts. The
/// phone's own random secret, kept in the Keychain, is what makes a member the same member.
@MainActor
@Observable
final class GroupStore {
    static let shared = GroupStore()
    struct Saved: Codable, Identifiable, Hashable { var id: String { code }; let code: String; var title: String; let kind: String }

    private(set) var groups: [Saved] = []
    /// Family groups that see how many prayers were logged today.
    private(set) var sharing: Set<String> = []
    var name: String { didSet { UserDefaults.standard.set(name, forKey: Self.nameKey) } }

    private static let listKey = "groups.saved", sharingKey = "groups.sharing", nameKey = "groups.name", secretKey = "groups.secret" // l10n-ignore (storage keys)

    private init() {
        let d = UserDefaults.standard
        groups = d.data(forKey: Self.listKey).flatMap { try? JSONDecoder().decode([Saved].self, from: $0) } ?? []
        sharing = Set(d.stringArray(forKey: Self.sharingKey) ?? [])
        name = d.string(forKey: Self.nameKey) ?? ""
    }

    private struct Body: Encodable, Sendable {
        var secret: String
        var kind: String?; var title: String?; var name: String?
        var juz: Int?; var member: String?
        var day: String?; var prayers: Int?; var pages: Int?; var share: Bool?
    }

    private var secret: String {
        if let s = KeychainStore.get(Self.secretKey) { return s }
        let s = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        KeychainStore.set(s, for: Self.secretKey)
        return s
    }

    func create(kind: String, title: String) async throws -> GroupInfo {
        let g = try await SmartAPI.post("v1/groups", Body(secret: secret, kind: kind, title: title, name: name), as: GroupInfo.self)
        remember(g)
        AnalyticsService.shared.count("group_create")
        return g
    }

    func send(_ action: String, code: String, juz: Int? = nil, member: String? = nil) async throws -> GroupInfo {
        let g = try await SmartAPI.post("v1/groups/\(code)/\(action)", Body(secret: secret, name: name, juz: juz, member: member), as: GroupInfo.self)
        if g.isMember { remember(g) } else if action == "leave" { forget(code) }
        return g
    }

    func setSharing(_ on: Bool, code: String) { if on { sharing.insert(code) } else { sharing.remove(code) }; UserDefaults.standard.set(Array(sharing), forKey: Self.sharingKey) }

    /// Sends today's numbers to one family group, or takes them back.
    func share(_ code: String, day: String, prayers: Int, pages: Int) async throws -> GroupInfo {
        let on = sharing.contains(code)
        return try await SmartAPI.post("v1/groups/\(code)/day", Body(secret: secret, day: on ? day : nil, prayers: on ? prayers : nil, pages: on ? pages : nil, share: on), as: GroupInfo.self)
    }

    func forget(_ code: String) { groups.removeAll { $0.code == code }; setSharing(false, code: code); save() }

    func eraseAll() {
        let mine = groups.map(\.code), key = secret
        // Leave each group, so the name does not stay behind on the server.
        Task { for code in mine { _ = try? await SmartAPI.post("v1/groups/\(code)/leave", Body(secret: key), as: GroupInfo.self) } }
        groups = []; sharing = []; name = ""
        KeychainStore.remove(Self.secretKey)
    }

    private func remember(_ g: GroupInfo) {
        if let i = groups.firstIndex(where: { $0.code == g.code }) { groups[i].title = g.title } else { groups.append(Saved(code: g.code, title: g.title, kind: g.kind)) }
        save()
    }
    private func save() { if let data = try? JSONEncoder().encode(groups) { UserDefaults.standard.set(data, forKey: Self.listKey) } }

    static func message(for error: Error) -> String {
        if case .badStatus(let s)? = error as? APIError {
            let known = [404: "groups.error.notFound", 400: "groups.error.name", 409: "groups.error.taken"][s]
            if let known {
                let text = L10n.t(known)
                if UIAccessibility.isVoiceOverRunning { SpeechService.shared.say(text) }
                return text
            }
        }
        return SmartAPI.message(for: error, otherwise: "groups.error.general")
    }
}

struct GroupsView: View {
    @Environment(AppRouter.self) private var router
    @State private var store = GroupStore.shared
    @State private var creating: String?
    @State private var code = ""

    var body: some View {
        List {
            if !store.groups.isEmpty {
                PageSection("groups.mine") {
                    ForEach(store.groups) { g in
                        NavigationLink(value: Route.group(g.code)) {
                            MihrabRowLabel(title: g.title, subtitle: L10n.t(g.kind == "family" ? "groups.family" : "groups.khatma"), systemImage: g.kind == "family" ? "house" : "flag.checkered")
                        }
                    }
                }
            }
            PageSection {
                Button { creating = "khatma" } label: { MihrabRowLabel(title: L10n.t("groups.newKhatma"), subtitle: L10n.t("groups.newKhatma.sub"), systemImage: "flag.checkered") }
                Button { creating = "family" } label: { MihrabRowLabel(title: L10n.t("groups.newFamily"), subtitle: L10n.t("groups.newFamily.sub"), systemImage: "house") }
            }
            PageSection {
                TextField(name: "groups.code", text: $code).accessibilityLabel(Text("groups.code")).textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                Button { router.push(.group(Self.clean(code))); code = "" } label: { Text("groups.openCode") }
                    .disabled(Self.clean(code).count != 8)
            } header: { Text("groups.join") } footer: { Text("groups.privacy") }
        }
        .mihrabScreen(.worship)
        .offlineNotice("offline.meaning")
        .screenTitle("groups.title")
        .trackScreen("groups")
        .sheet(item: Binding(get: { creating.map(NewKind.init) }, set: { creating = $0?.id })) { NewGroupSheet(kind: $0.id) { router.push(.group($0)) } }
    }

    private struct NewKind: Identifiable { let id: String }
    static func clean(_ s: String) -> String { String(s.uppercased().unicodeScalars.filter { CharacterSet(charactersIn: "ABCDEFGHJKLMNPQRSTUVWXYZ23456789").contains($0) }) }
}

private struct NewGroupSheet: View {
    let kind: String
    let created: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var store = GroupStore.shared
    @State private var title = ""
    @State private var working = false
    @State private var error: String?

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List {
                TextField(name: kind == "family" ? "groups.familyName" : "groups.khatmaName", text: $title)
                    .accessibilityLabel(Text(kind == "family" ? "groups.familyName" : "groups.khatmaName"))
                TextField(name: "groups.yourName", text: $store.name).accessibilityLabel(Text("groups.yourName")).textContentType(.givenName)
                if let error { Text(error).foregroundStyle(MihrabPalette.redAdaptive) }
                Text("groups.privacy").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
            }
            .mihrabScreen(.worship)
            .screenTitle(kind == "family" ? "groups.newFamily" : "groups.newKhatma")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("groups.create") {
                        working = true
                        Task {
                            do { let g = try await store.create(kind: kind, title: title); dismiss(); created(g.code) }
                            catch { self.error = GroupStore.message(for: error) }
                            working = false
                        }
                    }
                    .disabled(working || title.trimmingCharacters(in: .whitespaces).isEmpty || store.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .tint(.white)
    }
}

struct GroupView: View {
    let code: String
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var store = GroupStore.shared
    @State private var group: GroupInfo?
    @State private var error: String?
    @State private var working = false
    @State private var confirmLeave = false
    @State private var removing: GroupInfo.Member?

    var body: some View {
        @Bindable var store = store
        List {
            if let group {
                if group.isMember { member(group) }
                else {
                    PageSection {
                        Text(verbatim: group.title).font(Theme.title)
                        Text(L10n.t("groups.memberCount", group.memberCount)).foregroundStyle(MihrabPalette.textSecondary)
                        TextField(name: "groups.yourName", text: $store.name).accessibilityLabel(Text("groups.yourName")).textContentType(.givenName)
                        Button("groups.joinNow") { act("join") }.disabled(working || store.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    } footer: { Text("groups.privacy") }
                }
            } else if error == nil { ProgressView().frame(maxWidth: .infinity).accessibilityLabel(Text("common.loading")) }
            if let error {
                PageSection { Text(error).foregroundStyle(MihrabPalette.redAdaptive); Button("common.retry") { act("get") } }
            }
        }
        .mihrabScreen(.worship)
        .offlineNotice("offline.meaning")
        .screenTitle(Text(verbatim: group?.title ?? L10n.t("groups.title")), inline: true)
        .trackScreen("group")
        .refreshable { await load("get") }
        .task { await load("get"); await syncDay() }
        .toolbar {
            if let group, group.isMember {
                ShareLink(item: L10n.t(group.isFamily ? "groups.inviteFamily" : "groups.inviteKhatma", group.title, group.code) + "\nmihrab://group/\(group.code)") { Image(systemName: "person.badge.plus") }
                    .accessibilityLabel(Text("groups.invite"))
            }
        }
        .alert("groups.leaveConfirm", isPresented: $confirmLeave) {
            Button("groups.leave", role: .destructive) { Task { await load("leave"); dismiss() } }
            Button("common.cancel", role: .cancel) {}
        }
        .alert(Text(L10n.t("groups.removeConfirm", removing?.name ?? "")), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { m in
            Button("groups.remove", role: .destructive) { act("remove", member: m.id) }
            Button("common.cancel", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func member(_ g: GroupInfo) -> some View {
        let done = g.juz.filter(\.done).count, free = g.juz.filter { $0.member == nil }.count
        PageSection {
            VStack(alignment: .leading, spacing: 12) {
                GoldProgressBar(value: Double(done) / 30, height: 10).accessibilityHidden(true)
                Text(L10n.t("groups.progress", done, 30)).font(Theme.headline)
                Text(L10n.t("groups.round", g.round)).font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
            }
            .accessibilityElement(children: .combine)
            LabeledContent("groups.code") { Text(verbatim: g.code).font(.body.monospaced()).textSelection(.enabled) }
            if done == 30 { Button { act("newRound") } label: { Label("groups.newRound", systemImage: "arrow.clockwise") } }
            else if free > 0 { Button { act("distribute") } label: { Label(L10n.t("groups.distribute", free), systemImage: "person.3") } }
        }
        let mine = g.juz.filter { $0.member != nil && $0.member == g.me?.id }
        PageSection("groups.myJuz") {
            if mine.isEmpty { Text("groups.noJuz").foregroundStyle(MihrabPalette.textSecondary) }
            ForEach(mine) { j in
                HStack(spacing: 12) {
                    Button { act(j.done ? "undone" : "done", juz: j.number) } label: {
                        HStack(spacing: 12) { TickMark(done: j.done); Text(L10n.t("quran.juzNumber", j.number)).font(.body.weight(.semibold)) }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L10n.t("quran.juzNumber", j.number)))
                    .accessibilityValue(Text(j.done ? "guide.done" : "guide.notDone"))
                    .accessibilityAction(named: Text("groups.read")) { read(j.number) }
                    .accessibilityAction(named: Text("groups.release")) { if !j.done { act("release", juz: j.number) } }
                    Button { read(j.number) } label: { Image(systemName: "book").frame(minWidth: 44, minHeight: 44) }.buttonStyle(.borderless).accessibilityHidden(true)
                }
                .swipeActions { if !j.done { Button("groups.release") { act("release", juz: j.number) } } }
            }
        }
        PageSection("groups.allJuz") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 10)], spacing: 10) {
                ForEach(g.juz) { j in juzTile(j, g) }
            }
            .padding(.vertical, 6)
        }
        if g.isFamily {
            PageSection {
                Toggle("groups.shareDay", tile: "house", isOn: Binding(get: { store.sharing.contains(code) }, set: { store.setSharing($0, code: code); Task { await syncDay(force: true) } }))
            } footer: { Text("groups.shareDay.footer") }
        }
        PageSection(L10n.t("groups.memberCount", g.memberCount)) {
            ForEach(g.members) { m in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: m.isMe ? "\(m.name) (\(L10n.t("groups.me")))" : m.name).font(.body.weight(.medium))
                    Text(detail(m, g)).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .swipeActions { if g.isOwner && !m.isMe { Button("groups.remove", role: .destructive) { removing = m } } }
                .contextMenu { if g.isOwner && !m.isMe { Button("groups.remove", role: .destructive) { removing = m } } }
            }
            Button("groups.leave", role: .destructive) { confirmLeave = true }
        }
    }

    private func juzTile(_ j: GroupInfo.Juz, _ g: GroupInfo) -> some View {
        let owner = g.members.first { $0.id == j.member }
        let mine = owner?.isMe == true
        return Button { if j.member == nil { act("claim", juz: j.number) } else if mine { act(j.done ? "undone" : "done", juz: j.number) } } label: {
            VStack(spacing: 2) {
                Text(verbatim: TimeText.number(j.number, settings: model.settings)).font(.system(.title3, design: .serif).weight(.semibold))
                Text(verbatim: owner?.name ?? "").font(.caption2).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(j.done ? MihrabPalette.ink : MihrabPalette.textPrimary)
            .background(j.done ? AnyShapeStyle(MihrabPalette.goldLeaf) : AnyShapeStyle(MihrabPalette.gold.opacity(j.member == nil ? 0.04 : 0.14)), in: TileShape(notch: 7))
            .overlay(TileShape(notch: 7).strokeBorder(mine ? MihrabPalette.goldAdaptive : MihrabPalette.hairline, lineWidth: mine ? 1.6 : 0.8))
        }
        .buttonStyle(.plain)
        .disabled(working || (j.member != nil && !mine))
        .accessibilityLabel(Text(L10n.t("quran.juzNumber", j.number)))
        .accessibilityValue(Text(verbatim: owner.map { "\($0.name)، " + L10n.t(j.done ? "guide.done" : "guide.notDone") } ?? L10n.t("groups.free")))
        .accessibilityHint(Text(j.member == nil ? L10n.t("groups.claimHint") : ""))
    }

    private func detail(_ m: GroupInfo.Member, _ g: GroupInfo) -> String {
        var parts = [L10n.t("groups.juzDone", m.done)]
        if g.isFamily, m.day == DayKey.key(model.now, zone: model.timeZone), let p = m.prayers {
            parts.append(L10n.t("home.prayersCount", p, 5))
            if let pages = m.pages, pages > 0 { parts.append(L10n.t("groups.pagesToday", pages)) }
        }
        return parts.joined(separator: " · ")
    }

    private func read(_ juz: Int) {
        guard let start = model.content.quran?.juzStarts().first(where: { $0.id == juz }) else { return }
        AppRouter.shared.push(.surah(start.surah, ayah: start.ayah))
    }

    private func act(_ action: String, juz: Int? = nil, member: String? = nil) { Task { await load(action, juz: juz, member: member) } }

    private func load(_ action: String, juz: Int? = nil, member: String? = nil) async {
        guard !working else { return }
        working = true
        defer { working = false }
        do {
            let g = try await store.send(action, code: code, juz: juz, member: member)
            group = g
            error = nil
            switch action {
            case "done": g.juz.allSatisfy(\.done) ? MisbahaFeedback.shared.goalComplete() : MisbahaFeedback.shared.done()
            case "claim", "join", "distribute", "newRound": MisbahaFeedback.shared.done()
            default: break
            }
        } catch {
            self.error = GroupStore.message(for: error)
            if UIAccessibility.isVoiceOverRunning, let e = self.error { SpeechService.shared.say(e) }
        }
    }

    private func syncDay(force: Bool = false) async {
        guard let g = group, g.isFamily, g.isMember, force || store.sharing.contains(code) else { return }
        let tracker = PrayerTracker(context: context, zone: model.timeZone), key = DayKey.key(Date(), zone: model.timeZone)
        if let updated = try? await store.share(code, day: key, prayers: tracker.completedCount(dayKey: key), pages: tracker.quranPages(dayKey: key)) { group = updated }
    }
}
