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
    guard let price = prices.first(where: {
      plausiblePricePerLitre.contains($0 / priceFactor)
    }) else { return nil }

    let normalized = PumpReading(
      quantity: quantity, unitPrice: price, quantityUnit: quantityUnit, priceUnit: priceUnit, currencyCode: currencyCode
    )
    guard let total else {
      guard quantity * quantityFactor <= maximumUnverifiedLitres,
            normalized.calculatedTotal <= usualMaximumTotal else { return nil }
      return normalized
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
      }.filter {
        $0.matchesSaleTotal(candidateTotal)
          && (($0.quantity == quantity && price == unitPrice && candidateTotal == total)
            || ($0.quantity * quantityFactor <= maximumUnverifiedLitres && candidateTotal <= usualMaximumTotal))
      }
      if matches.count == 1 { return matches.first }
    }
    return nil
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
