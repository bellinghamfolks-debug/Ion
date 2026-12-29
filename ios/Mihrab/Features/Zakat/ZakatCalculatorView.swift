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
        List {
            PageSection {
                Text("zakat.intro").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                Picker("zakat.currency", selection: $currency) {
                    ForEach(Self.currencies, id: \.self) { code in
                        Text(verbatim: currencyName(code)).tag(code)
                    }
                }
                .wrappingPickers()
            }
            PageSection {
                DecimalField(title: "zakat.goldPrice", value: $input.goldPricePerGram)
                DecimalField(title: "zakat.silverPrice", value: $input.silverPricePerGram)
                Picker("zakat.nisabBasis", selection: $input.nisabBasis) {
                    Text("zakat.nisab.silver").tag(NisabBasis.silver)
                    Text("zakat.nisab.gold").tag(NisabBasis.gold)
                }
                .wrappingPickers()
                pricesStatus
            } header: { Text("zakat.prices") }
            PageSection("zakat.assets") {
                DecimalField(title: "zakat.cash", value: $input.cash, id: "zakat.cash")
                DecimalField(title: "zakat.bank", value: $input.bankBalances, id: "zakat.bank")
                DecimalField(title: "zakat.goldGrams", value: $input.goldGrams, unit: "zakat.gramUnit", id: "zakat.goldGrams")
                Picker("zakat.goldKarat", selection: $goldKarat) {
                    ForEach([24, 22, 21, 18], id: \.self) { k in Text(L10n.t("zakat.karat", k)).tag(k) }
                }
                .wrappingPickers()
                DecimalField(title: "zakat.silverGrams", value: $input.silverGrams, unit: "zakat.gramUnit", id: "zakat.silverGrams")
                DecimalField(title: "zakat.trade", value: $input.tradeGoodsValue, id: "zakat.trade")
                DecimalField(title: "zakat.receivables", value: $input.receivables, id: "zakat.receivables")
            }
            PageSection("zakat.liabilities") {
                DecimalField(title: "zakat.debts", value: $input.debtsDueNow, id: "zakat.debts")
                Toggle("zakat.hawl", isOn: $input.hawlCompleted)
            }
            PageSection("zakat.result") {
                LabeledContent("zakat.total", value: format(result.totalZakatable))
                LabeledContent("zakat.nisab", value: result.nisabValue > 0 ? format(result.nisabValue) : L10n.t("zakat.enterPrice"))
                if !input.hawlCompleted {
                    Text("zakat.noHawl").foregroundStyle(MihrabPalette.textSecondary)
                } else if result.nisabValue == 0 {
                    Text(LocalizedStringKey(prices.isLoading ? "zakat.loadingPrices" : "zakat.needPrice")).foregroundStyle(.orange)
                } else if result.reachesNisab {
                    LabeledContent("zakat.due") { Text(format(result.zakatDue)).font(.title3.bold()).foregroundStyle(Theme.accent) }
                } else {
                    Text("zakat.belowNisab").foregroundStyle(MihrabPalette.textSecondary)
                }
            }
            .accessibilityElement(children: .contain)
            PageSection {
                Text("zakat.disclaimer").font(.footnote).foregroundStyle(MihrabPalette.textSecondary)
                NavigationLink(value: Route.zakatFitr) { Text("zakat.fitr.title") }
                Button("common.reset", role: .destructive) {
                    input = ZakatInput()
                    applyPrices()
                }
            }
        }
        .mihrabScreen(.worship)
        .offlineNotice(prices.quote(for: currency) == nil ? "offline.pricesNone" : "offline.pricesSaved")
        .screenTitle("zakat.title")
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
                Text("zakat.loadingPrices").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            }
            .accessibilityElement(children: .combine)
        } else if let q = prices.quote(for: currency) {
            Text(L10n.t("zakat.pricesUpdated", q.updatedText)).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
            Button {
                Task { await prices.load(currency: currency, force: true); applyPrices(overwrite: true) }
            } label: { Label("zakat.refreshPrices", systemImage: "arrow.clockwise") }
        } else {
            Text("zakat.pricesOffline").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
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
    /// For UI tests.
    var id: String = ""
    @State private var text = ""
    @FocusState private var focused: Bool

    /// The field itself is the one VoiceOver element of the row (its name, unit and value) and it
    /// spans the row under the visible label, so a tap anywhere lands on it. (Asking for the focus
    /// from a tap beside the field was now and then ignored after scrolling, and VoiceOver's
    /// double-tap lands in the middle of the row.) "Done" above the number pad closes it.
    var body: some View {
        ZStack {
            // The strips above and below the field, which is only as tall as its text.
            Color.clear.contentShape(Rectangle()).onTapGesture { focused = true }.accessibilityHidden(true)
            HStack(alignment: .center, spacing: 10) {
                Text(title)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: 140, height: 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            HStack(spacing: 6) {
                TextField(text: $text, prompt: Text(verbatim: "0").foregroundStyle(MihrabPalette.textSecondary)) { Text(title) }
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused($focused)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityLabel(unit.map { Text(title) + Text(verbatim: "، ") + Text($0) } ?? Text(title))
                    .accessibilityHint(Text("zakat.field.hint"))
                    .accessibilityIdentifier(id)
                    .onChange(of: text) { _, t in
                        if let d = Self.parse(t) { if d != value { value = d } } else if t.isEmpty { value = 0 }
                    }
                if let unit { Text(unit).foregroundStyle(MihrabPalette.textSecondary).accessibilityHidden(true) }
            }
        }
        .frame(minHeight: 44)
        .toolbar {
            if focused {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("common.done") { focused = false }
                        .accessibilityIdentifier("keyboard.done") // l10n-ignore (UI test identifier)
                }
            }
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
        List {
            PageSection { Text("zakat.fitr.intro").font(.footnote) }
            PageSection {
                Stepper(value: $people, in: 1...40) { Text(L10n.t("zakat.fitr.people", people)) }
                LabeledContent("zakat.fitr.amount", value: L10n.t("zakat.fitr.kg", NSDecimalNumber(decimal: kg).doubleValue))
                DecimalField(title: "zakat.fitr.price", value: $pricePerKg)
                if pricePerKg > 0 {
                    LabeledContent("zakat.fitr.cost", value: (kg * pricePerKg).formatted(.currency(code: currency)))
                }
            }
            PageSection { Text("zakat.fitr.timing") ; Text("zakat.fitr.note").foregroundStyle(MihrabPalette.textSecondary) }
                .font(.footnote)
        }
        .mihrabScreen(.worship)
        .screenTitle("zakat.fitr.title")
    }
}
