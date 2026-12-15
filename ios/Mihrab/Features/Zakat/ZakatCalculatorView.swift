import SwiftUI
import PrayerKit

/// Zakat on wealth. Gold and silver prices are filled in automatically from today's market
/// (the user can still change them); results are guidance, and the screen points to a
/// qualified scholar for special cases.
struct ZakatCalculatorView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("zakat.currency") private var currency = Locale.current.currency?.identifier ?? "SAR"
    @AppStorage("zakat.goldKarat") private var goldKarat = 21
    @State private var input = ZakatInput()
    @State private var prices = MetalPrices.shared

    private static let currencies = ["SAR", "AED", "KWD", "QAR", "BHD", "OMR", "EGP", "JOD", "IQD", "MAD", "DZD", "TND",
                                     "LYD", "SDN", "TRY", "PKR", "INR", "BDT", "IDR", "MYR", "IRR", "AFN", "NGN",
                                     "GBP", "EUR", "USD", "CAD", "AUD"]

    var body: some View {
        let result = ZakatCalculator.calculate(effectiveInput)
        Form {
            Section {
                Text("zakat.intro").font(.footnote).foregroundStyle(.secondary)
                Picker("zakat.currency", selection: $currency) {
                    ForEach(Self.currencies, id: \.self) { code in
                        Text(verbatim: currencyName(code)).tag(code)
                    }
                }
            }
            Section {
                DecimalField(title: "zakat.goldPrice", value: $input.goldPricePerGram)
                DecimalField(title: "zakat.silverPrice", value: $input.silverPricePerGram)
                Picker("zakat.nisabBasis", selection: $input.nisabBasis) {
                    Text("zakat.nisab.silver").tag(NisabBasis.silver)
                    Text("zakat.nisab.gold").tag(NisabBasis.gold)
                }
                pricesStatus
            } header: { Text("zakat.prices") }
            Section("zakat.assets") {
                DecimalField(title: "zakat.cash", value: $input.cash)
                DecimalField(title: "zakat.bank", value: $input.bankBalances)
                DecimalField(title: "zakat.goldGrams", value: $input.goldGrams, unit: "zakat.gramUnit")
                Picker("zakat.goldKarat", selection: $goldKarat) {
                    ForEach([24, 22, 21, 18], id: \.self) { k in Text(L10n.t("zakat.karat", k)).tag(k) }
                }
                DecimalField(title: "zakat.silverGrams", value: $input.silverGrams, unit: "zakat.gramUnit")
                DecimalField(title: "zakat.trade", value: $input.tradeGoodsValue)
                DecimalField(title: "zakat.receivables", value: $input.receivables)
            }
            Section("zakat.liabilities") {
                DecimalField(title: "zakat.debts", value: $input.debtsDueNow)
                Toggle("zakat.hawl", isOn: $input.hawlCompleted)
            }
            Section("zakat.result") {
                LabeledContent("zakat.total", value: format(result.totalZakatable))
                LabeledContent("zakat.nisab", value: result.nisabValue > 0 ? format(result.nisabValue) : L10n.t("zakat.enterPrice"))
                if !input.hawlCompleted {
                    Text("zakat.noHawl").foregroundStyle(.secondary)
                } else if result.nisabValue == 0 {
                    Text(LocalizedStringKey(prices.isLoading ? "zakat.loadingPrices" : "zakat.needPrice")).foregroundStyle(.orange)
                } else if result.reachesNisab {
                    LabeledContent("zakat.due") { Text(format(result.zakatDue)).font(.title3.bold()).foregroundStyle(Theme.accent) }
                } else {
                    Text("zakat.belowNisab").foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .contain)
            Section {
                Text("zakat.disclaimer").font(.footnote).foregroundStyle(.secondary)
                NavigationLink(value: Route.zakatFitr) { Text("zakat.fitr.title") }
                Button("common.reset", role: .destructive) {
                    input = ZakatInput()
                    applyPrices()
                }
            }
        }
        .mihrabScreen(.worship)
        .offlineNotice(prices.quote(for: currency) == nil ? "offline.pricesNone" : "offline.pricesSaved")
        .navigationTitle("zakat.title")
        .trackScreen("zakat")
        .scrollDismissesKeyboard(.interactively)
        .task(id: currency) {
            await prices.load(currency: currency)
            applyPrices()
        }
        .onChange(of: Connectivity.shared.isOnline) { _, online in
            // Prices come by themselves when the connection is back.
            guard online, prices.quote(for: currency) == nil else { return }
            Task { await prices.load(currency: currency, force: true); applyPrices(overwrite: true) }
        }
    }

    /// The calculator works in pure gold; jewellery of lower karat counts in proportion.
    private var effectiveInput: ZakatInput {
        var i = input
        i.goldGrams = input.goldGrams * Decimal(goldKarat) / 24
        return i
    }

    @ViewBuilder private var pricesStatus: some View {
        if prices.isLoading {
            HStack(spacing: 8) {
                ProgressView().accessibilityHidden(true)
                Text("zakat.loadingPrices").font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else if let q = prices.quote(for: currency) {
            Text(L10n.t("zakat.pricesUpdated", q.updatedText)).font(.caption).foregroundStyle(.secondary)
            Button {
                Task { await prices.load(currency: currency, force: true); applyPrices(overwrite: true) }
            } label: { Label("zakat.refreshPrices", systemImage: "arrow.clockwise") }
        } else {
            Text("zakat.pricesOffline").font(.caption).foregroundStyle(.secondary)
            Button {
                Task { await prices.load(currency: currency, force: true); applyPrices(overwrite: true) }
            } label: { Label("zakat.refreshPrices", systemImage: "arrow.clockwise") }
        }
    }

    /// Fills today's prices in, without replacing a price the user typed for this currency.
    private func applyPrices(overwrite: Bool = false) {
        guard let q = prices.quote(for: currency) else { return }
        if overwrite || input.goldPricePerGram == 0 || prices.lastApplied[.gold] == input.goldPricePerGram {
            input.goldPricePerGram = q.goldPerGram
        }
        if overwrite || input.silverPricePerGram == 0 || prices.lastApplied[.silver] == input.silverPricePerGram {
            input.silverPricePerGram = q.silverPerGram
        }
        prices.lastApplied = [.gold: q.goldPerGram, .silver: q.silverPerGram]
    }

    private func currencyName(_ code: String) -> String {
        let name = TimeText.locale(for: model.settings).localizedString(forCurrencyCode: code) ?? code
        return "\(name) (\(code))"
    }

    private func format(_ d: Decimal) -> String {
        d.formatted(.currency(code: currency).locale(TimeText.locale(for: model.settings)))
    }
}

/// A number field backed by text, so any digits the keyboard sends (Arabic-Indic, Persian
/// or Latin, with either decimal mark) are understood and nothing the user types can crash it.
struct DecimalField: View {
    let title: LocalizedStringKey
    @Binding var value: Decimal
    var unit: LocalizedStringKey?
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(title, text: $text, prompt: Text(verbatim: "0"))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused($focused)
                    .onChange(of: text) { _, t in
                        if let d = Self.parse(t) { if d != value { value = d } } else if t.isEmpty { value = 0 }
                    }
                if let unit { Text(unit).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: 170)
        }
        .onAppear { text = Self.display(value) }
        .onChange(of: value) { _, v in
            if !focused || Self.parse(text) != v { text = Self.display(v) }
        }
    }

    static func display(_ d: Decimal) -> String {
        guard d != 0 else { return "" }
        let n = NSDecimalNumber(decimal: d)
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.maximumFractionDigits = 2
        return f.string(from: n) ?? n.stringValue
    }

    static func parse(_ s: String) -> Decimal? {
        var out = ""
        var seenMark = false
        for ch in s {
            if let v = ch.wholeNumberValue, ch.isNumber {
                out.append(String(v))
            } else if ch == "." || ch == "," || ch == "\u{066B}" {
                // "," is treated as a decimal mark only once and only when no "." appears.
                if ch == "," && s.contains(".") { continue }
                if seenMark { continue }
                seenMark = true
                out.append(".")
            }
        }
        guard !out.isEmpty, out != "." else { return nil }
        return Decimal(string: out, locale: Locale(identifier: "en_US_POSIX"))
    }
}

struct ZakatAlFitrView: View {
    @Environment(AppModel.self) private var model
    @State private var people = 1
    @State private var pricePerKg: Decimal = 0
    @AppStorage("zakat.currency") private var currency = Locale.current.currency?.identifier ?? "SAR"

    var body: some View {
        let kg = ZakatAlFitr.totalKilograms(people: people)
        Form {
            Section { Text("zakat.fitr.intro").font(.footnote) }
            Section {
                Stepper(value: $people, in: 1...40) { Text(L10n.t("zakat.fitr.people", people)) }
                LabeledContent("zakat.fitr.amount", value: L10n.t("zakat.fitr.kg", NSDecimalNumber(decimal: kg).doubleValue))
                DecimalField(title: "zakat.fitr.price", value: $pricePerKg)
                if pricePerKg > 0 {
                    LabeledContent("zakat.fitr.cost", value: (kg * pricePerKg).formatted(.currency(code: currency)))
                }
            }
            Section { Text("zakat.fitr.timing") ; Text("zakat.fitr.note").foregroundStyle(.secondary) }
                .font(.footnote)
        }
        .mihrabScreen(.worship)
        .navigationTitle("zakat.fitr.title")
    }
}
