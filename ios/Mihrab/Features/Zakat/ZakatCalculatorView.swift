import SwiftUI
import PrayerKit

/// Zakat on wealth. Prices are entered by the user (the app does not guess market prices);
/// results are guidance and the screen points to a qualified scholar for special cases.
struct ZakatCalculatorView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("zakat.currency") private var currency = Locale.current.currency?.identifier ?? "SAR"
    @State private var input = ZakatInput()

    var body: some View {
        let result = ZakatCalculator.calculate(input)
        Form {
            Section {
                Text("zakat.intro").font(.footnote).foregroundStyle(.secondary)
                Picker("zakat.currency", selection: $currency) {
                    ForEach(["SAR", "AED", "KWD", "QAR", "BHD", "OMR", "EGP", "JOD", "MAD", "TRY", "PKR", "IDR", "MYR", "GBP", "EUR", "USD", "CAD"], id: \.self) {
                        Text($0).tag($0)
                    }
                }
            }
            Section("zakat.prices") {
                money("zakat.goldPrice", $input.goldPricePerGram)
                money("zakat.silverPrice", $input.silverPricePerGram)
                Picker("zakat.nisabBasis", selection: $input.nisabBasis) {
                    Text("zakat.nisab.silver").tag(NisabBasis.silver)
                    Text("zakat.nisab.gold").tag(NisabBasis.gold)
                }
                Text("zakat.pricesNote").font(.caption).foregroundStyle(.secondary)
            }
            Section("zakat.assets") {
                money("zakat.cash", $input.cash)
                money("zakat.bank", $input.bankBalances)
                grams("zakat.goldGrams", $input.goldGrams)
                grams("zakat.silverGrams", $input.silverGrams)
                money("zakat.trade", $input.tradeGoodsValue)
                money("zakat.receivables", $input.receivables)
            }
            Section("zakat.liabilities") {
                money("zakat.debts", $input.debtsDueNow)
                Toggle("zakat.hawl", isOn: $input.hawlCompleted)
            }
            Section("zakat.result") {
                LabeledContent("zakat.total", value: format(result.totalZakatable))
                LabeledContent("zakat.nisab", value: result.nisabValue > 0 ? format(result.nisabValue) : L10n.t("zakat.enterPrice"))
                if !input.hawlCompleted {
                    Text("zakat.noHawl").foregroundStyle(.secondary)
                } else if result.nisabValue == 0 {
                    Text("zakat.needPrice").foregroundStyle(.orange)
                } else if result.reachesNisab {
                    LabeledContent("zakat.due") { Text(format(result.zakatDue)).font(.title3.bold()).foregroundStyle(Theme.accent) }
                } else {
                    Text("zakat.belowNisab").foregroundStyle(.secondary)
                }
            }
            Section {
                Text("zakat.disclaimer").font(.footnote).foregroundStyle(.secondary)
                NavigationLink { ZakatAlFitrView() } label: { Text("zakat.fitr.title") }
                Button("common.reset", role: .destructive) { input = ZakatInput() }
            }
        }
        .mihrabScreen(.worship)
        .navigationTitle("zakat.title")
        .trackScreen("zakat")
        .scrollDismissesKeyboard(.interactively)
    }

    private func money(_ title: LocalizedStringKey, _ value: Binding<Decimal>) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 160)
        }
    }

    private func grams(_ title: LocalizedStringKey, _ value: Binding<Decimal>) -> some View {
        LabeledContent(title) {
            HStack {
                TextField(title, value: value, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                Text("zakat.gramUnit").foregroundStyle(.secondary)
            }
            .frame(maxWidth: 160)
        }
    }

    private func format(_ d: Decimal) -> String {
        d.formatted(.currency(code: currency).locale(TimeText.locale(for: model.settings)))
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
                LabeledContent("zakat.fitr.price") {
                    TextField("zakat.fitr.price", value: $pricePerKg, format: .number)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 140)
                }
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
