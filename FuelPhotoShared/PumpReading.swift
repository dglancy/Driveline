//
//  PumpReading.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation

nonisolated struct PumpReading: Sendable {
  enum Volume: String {
    case litres = "L"
    case gallons = "gal"

    var litresPerUnit: Double {
      self == .litres ? 1 : Measurement(value: 1, unit: UnitVolume.gallons).converted(to: .liters).value
    }
  }

  let quantity: Decimal
  let unitPrice: Decimal
  let quantityUnit: Volume?
  let priceUnit: Volume?
  let currencyCode: String?

  func converted(litresPerUnit: Double) -> (quantity: Double, price: Decimal) {
    let quantityFactor = (quantityUnit ?? priceUnit)?.litresPerUnit ?? litresPerUnit
    let priceFactor = (priceUnit ?? quantityUnit)?.litresPerUnit ?? litresPerUnit
    return (
      NSDecimalNumber(decimal: quantity).doubleValue * quantityFactor / litresPerUnit,
      unitPrice * Decimal(litresPerUnit) / Decimal(priceFactor)
    )
  }

  func matchesSaleTotal(_ total: Decimal) -> Bool {
    abs(calculatedTotal - total) <= Decimal(2) / 100
  }

  func reconcilingSale(_ total: Decimal?, totalHasDecimal: Bool) -> PumpReading? {
    let currencyScale: Decimal
    switch currencyCode {
    case "EUR", "GBP": currencyScale = 1
    case "SEK", "NOK": currencyScale = 10
    default: return total.map { matchesSaleTotal($0) } == false ? nil : self
    }

    let usualMaximumTotal = 165 * currencyScale
    let plausiblePricePerLitre = (currencyScale / 2)...(currencyScale * 365 / 100)
    let priceFactor = Decimal((priceUnit ?? quantityUnit)?.litresPerUnit ?? 1)
    let prices = [unitPrice, unitPrice / 10, unitPrice * 10, unitPrice / 100, unitPrice / 1_000]
    guard let price = prices.first(where: {
      plausiblePricePerLitre.contains($0 / priceFactor)
    }) else { return nil }

    let normalized = PumpReading(
      quantity: quantity, unitPrice: price, quantityUnit: quantityUnit, priceUnit: priceUnit, currencyCode: currencyCode
    )
    guard let total else {
      return (price == unitPrice || normalized.calculatedTotal <= usualMaximumTotal) ? normalized : nil
    }

    var totals = [total]
    if !totalHasDecimal, total >= 1_000 * currencyScale, total / 100 <= usualMaximumTotal {
      totals.insert(total / 100, at: 0)
    }

    let quantities = [quantity, quantity / 10, quantity * 10, quantity / 100, quantity * 100, quantity / 1_000]
    for candidateTotal in totals {
      let matches = quantities.map {
        PumpReading(
          quantity: $0, unitPrice: price, quantityUnit: quantityUnit, priceUnit: priceUnit, currencyCode: currencyCode
        )
      }.filter { $0.matchesSaleTotal(candidateTotal) }
      if matches.count == 1 { return matches.first }
    }
    return nil
  }

  private var calculatedTotal: Decimal {
    let quantityFactor = (quantityUnit ?? priceUnit)?.litresPerUnit ?? 1
    let priceFactor = (priceUnit ?? quantityUnit)?.litresPerUnit ?? 1
    return quantity * unitPrice * Decimal(quantityFactor / priceFactor)
  }
}
