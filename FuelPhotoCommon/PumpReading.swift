//
//  PumpReading.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation

nonisolated struct PumpReading: Codable, Sendable {
  enum Volume: String, Codable, Sendable {
    case litres = "L"
    case gallons = "gal"
    case imperialGallons = "UK gal"

    var decimalLitres: Decimal {
      switch self {
      case .litres: 1
      case .gallons: Decimal(378_541_178) / 100_000_000
      case .imperialGallons: Decimal(454_609) / 100_000
      }
    }
  }

  let quantity: Decimal
  let unitPrice: Decimal
  let quantityUnit: Volume?
  let priceUnit: Volume?
  let currencyCode: String?
  var observedTotal: Decimal?
  var observedQuantity: String?
  var observedUnitPrice: String?
  var observedCurrency: String?
  var source: String?
  var needsReview: Bool?

  func decimalAmounts(litresPerUnit: Decimal) -> (quantity: Decimal, price: Decimal) {
    let quantityFactor = (quantityUnit ?? priceUnit)?.decimalLitres ?? litresPerUnit
    let priceFactor = (priceUnit ?? quantityUnit)?.decimalLitres ?? litresPerUnit
    return (quantity * (quantityFactor / litresPerUnit), unitPrice * (litresPerUnit / priceFactor))
  }

  func matchesSaleTotal(_ total: Decimal) -> Bool {
    abs(calculatedTotal - total) <= Decimal(2) / 100
  }

  func reconcilingSale(_ total: Decimal?, totalHasDecimal: Bool) -> PumpReading? {
    let quantityFactor = (quantityUnit ?? priceUnit)?.decimalLitres ?? 1
    let maximumUnverifiedLitres: Decimal = 100
    guard quantity > 0, unitPrice > 0 else { return nil }
    guard let currencyScale else {
      guard quantity * quantityFactor <= maximumUnverifiedLitres, let total, matchesSaleTotal(total) else { return nil }
      return self
    }

    let usualMaximumTotal = 165 * currencyScale
    let plausiblePricePerLitre = (currencyScale / 2)...(currencyScale * 365 / 100)
    let priceFactor = (priceUnit ?? quantityUnit)?.decimalLitres ?? 1
    let prices = [unitPrice, unitPrice / 10, unitPrice * 10, unitPrice / 100, unitPrice / 1_000]
    let plausible = Set(prices.filter { plausiblePricePerLitre.contains($0 / priceFactor) })
    guard let total else {
      guard plausible.count == 1, let price = plausible.first,
            quantity * quantityFactor <= maximumUnverifiedLitres else { return nil }
      let normalized = PumpReading(
        quantity: quantity, unitPrice: price, quantityUnit: quantityUnit, priceUnit: priceUnit, currencyCode: currencyCode
      )
      return normalized.calculatedTotal <= usualMaximumTotal ? normalized : nil
    }

    return reconcile(total: total, totalHasDecimal: totalHasDecimal, scale: currencyScale, prices: plausible)
  }

  private func reconcile(total: Decimal, totalHasDecimal: Bool, scale: Decimal, prices: Set<Decimal>) -> PumpReading? {
    let quantityFactor = (quantityUnit ?? priceUnit)?.decimalLitres ?? 1
    var totals = [total]
    if !totalHasDecimal, total >= 1_000 * scale { totals.append(total / 100) }
    let quantities = Set([quantity, quantity / 10, quantity * 10, quantity / 100, quantity * 100, quantity / 1_000])
    var match: PumpReading?
    for price in prices {
      for value in quantities {
        var candidate = PumpReading(
          quantity: value, unitPrice: price, quantityUnit: quantityUnit, priceUnit: priceUnit, currencyCode: currencyCode
        )
        for amount in totals where candidate.matchesSaleTotal(amount) {
          let unchanged = value == quantity && price == unitPrice && amount == total
          guard unchanged || value * quantityFactor <= 150 else { continue }
          guard match == nil else { return nil }
          candidate.observedTotal = amount
          match = candidate
        }
      }
    }
    return match
  }

  private var currencyScale: Decimal? {
    switch currencyCode {
    case "EUR", "GBP": 1
    case "SEK", "NOK": 10
    default: nil
    }
  }

  private var calculatedTotal: Decimal {
    let quantityFactor = (quantityUnit ?? priceUnit)?.decimalLitres ?? 1
    let priceFactor = (priceUnit ?? quantityUnit)?.decimalLitres ?? 1
    return quantity * unitPrice * quantityFactor / priceFactor
  }
}
