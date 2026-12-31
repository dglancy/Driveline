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

  func converted(litresPerUnit: Double) -> (quantity: Double, price: Decimal) {
    let quantityFactor = (quantityUnit ?? priceUnit)?.litresPerUnit ?? litresPerUnit
    let priceFactor = (priceUnit ?? quantityUnit)?.litresPerUnit ?? litresPerUnit
    return (
      NSDecimalNumber(decimal: quantity).doubleValue * quantityFactor / litresPerUnit,
      unitPrice * Decimal(litresPerUnit) / Decimal(priceFactor)
    )
  }

  func matchesSaleTotal(_ total: Decimal) -> Bool {
    let quantityFactor = (quantityUnit ?? priceUnit)?.litresPerUnit ?? 1
    let priceFactor = (priceUnit ?? quantityUnit)?.litresPerUnit ?? 1
    let calculated = quantity * unitPrice * Decimal(quantityFactor / priceFactor)
    return abs(calculated - total) <= Decimal(2) / 100
  }
}
