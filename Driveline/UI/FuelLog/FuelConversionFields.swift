//
//  FuelConversionFields.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI

struct FuelRateRequest: Equatable {
  let base: String
  let quote: String
  let day: String

  init(base: String, quote: String, date: Date) {
    self.base = base
    self.quote = quote
    day = FuelExchangeRates.day(date)
  }

  func resolve(manual: Decimal?, usesManualRate: Bool, automatic: FuelRate?) -> FuelRate? {
    if base == quote {
      return FuelRate(base: base, quote: quote, rate: 1, date: day, source: .identity)
    }
    guard usesManualRate else { return automatic }
    guard let manual, manual > 0 else { return nil }
    return FuelRate(base: base, quote: quote, rate: manual, date: day, source: .manual)
  }
}

struct FuelCurrencyPicker: View {
  let title: LocalizedStringKey
  @Binding var currency: String

  var body: some View {
    NavigationLink {
      FuelCurrencySelection(title: title, currency: $currency)
    } label: {
      LabeledContent {
        Text(verbatim: currency)
      } label: {
        Text(title)
      }
    }
  }
}

private struct FuelCurrencySelection: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale
  @State private var search = ""
  let title: LocalizedStringKey
  @Binding var currency: String

  private var currencies: [FuelCurrencyDisplay] {
    FuelCurrencyDisplay.options(locale: locale, search: search)
  }

  var body: some View {
    List(currencies, id: \.code) { option in
      Button {
        currency = option.code
        dismiss()
      } label: {
        LabeledContent(option.name, value: option.code)
      }
      .accessibilityAddTraits(currency == option.code ? .isSelected : [])
    }
    .navigationTitle(title)
    .searchable(text: $search)
  }
}

struct FuelConversionFields: View {
  @Binding var currency: String
  @Binding var manualRate: String
  let presenter: FuelStopPresenter
  let total: Decimal?
  let rate: FuelRate?
  let homeCurrency: String
  let needsReview: Bool

  var body: some View {
    Section {
      FuelCurrencyPicker(title: "Local Currency", currency: $currency)
      if needsReview {
        Label("Review Pump Reading", systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
      }
      if let total {
        LabeledContent("Total Cost", value: presenter.money(total))
      }
      if currency != homeCurrency {
        LabeledContent("Exchange Rate") {
          TextField(
            "Exchange Rate", text: $manualRate,
            prompt: rate.map { Text(verbatim: presenter.exchangeRate($0.rate)) }
          )
          .keyboardType(.decimalPad)
          .multilineTextAlignment(.trailing)
        }
        if let rate {
          if let total {
            LabeledContent(
              presenter.homeTotalTitle(code: homeCurrency),
              value: presenter.money(total * rate.rate, code: homeCurrency)
            )
          }
          LabeledContent("Rate Date", value: presenter.rateDate(rate.date))
        } else {
          Text("Exchange Rate Unavailable").foregroundStyle(.secondary)
        }
      }
    }
  }
}

extension FuelStopPresenter {
  func homeTotalTitle(code: String) -> String {
    String(localized: "Total in \(code)", comment: "Fuel cost label. The placeholder is the ISO currency code.")
  }
}
