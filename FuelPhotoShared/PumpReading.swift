//
//  PumpReading.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreGraphics
import Foundation

nonisolated struct PumpReading: Sendable {
  struct Fragment {
    let text: String
    let bounds: CGRect
  }

  private enum Volume: Hashable {
    case litres
    case gallons

    var litresPerUnit: Double {
      self == .litres ? 1 : Measurement(value: 1, unit: UnitVolume.gallons).converted(to: .liters).value
    }
  }

  private struct Reading: Hashable {
    let value: Decimal
    let volume: Volume?
  }

  private static let volume = #"\b(lit(?:er|re)s?|l|gal(?:lons?)?)\b"#
  private static let price = #"(?:\b(?:unit price|price per unit|prix unitaire|prix au litre|preis pro liter|cena za litr|prijs per liter)\b|(?:/\s*|\bper\s+)"# + volume + ")"
  private static let minorCurrency = #"\b(?:pence|cents?)\b|\bp\s*/|[0-9]p\s*/|¢"#
  private static let total = #"\b(total|sale|amount due|gesamt|totaal|razem)\b"#
  private static let quantity = #"\b(quantity|volume|meng[e]?|hoeveelheid|ilość|quantité)\b"#
  private static let number = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,-])[0-9]+(?:[.,][0-9]+)?(?![\p{N}.,])"#)

  private let quantity: Reading?
  private let unitPrice: Reading?

  init(rows: [String]) {
    var quantities = Set<Reading>()
    var prices = Set<Reading>()
    let rows = rows.map { $0.lowercased() }
    let labels = rows.indices.filter { index in
      Self.values(in: rows[index]).isEmpty && Self.isLabel(rows[index])
    }
    let above = labels.count { Self.standaloneValue(in: rows, at: $0 - 1) != nil }
    let below = labels.count { Self.standaloneValue(in: rows, at: $0 + 1) != nil }

    for (index, row) in rows.enumerated() {
      let isPrice = Self.matches(row, pattern: Self.price)
      let unit = Self.unit(in: row)
      let isQuantity = Self.matches(row, pattern: Self.quantity) || unit != nil
      guard !Self.matches(row, pattern: Self.total), isPrice || isQuantity else { continue }
      let values = Self.values(in: row)
      let value: Decimal?
      if values.isEmpty {
        let previous = Self.standaloneValue(in: rows, at: index - 1)
        let next = Self.standaloneValue(in: rows, at: index + 1)
        if above > below {
          value = previous
        } else if below > above {
          value = next
        } else {
          value = previous == nil || next == nil || previous == next ? previous ?? next : nil
        }
      } else {
        value = values.count == 1 ? values.first : nil
      }
      guard let value else { continue }
      let amount = isPrice && Self.matches(row, pattern: Self.minorCurrency) ? value / 100 : value
      let reading = Reading(value: amount, volume: unit)
      if isPrice { prices.insert(reading) } else { quantities.insert(reading) }
    }
    quantity = quantities.count == 1 ? quantities.first : nil
    unitPrice = prices.count == 1 ? prices.first : nil
  }

  func converted(litresPerUnit: Double) -> (quantity: Double?, price: Decimal?) {
    let quantityFactor = (quantity?.volume ?? unitPrice?.volume)?.litresPerUnit ?? litresPerUnit
    let priceFactor = (unitPrice?.volume ?? quantity?.volume)?.litresPerUnit ?? litresPerUnit
    return (
      quantity.map { NSDecimalNumber(decimal: $0.value).doubleValue * quantityFactor / litresPerUnit },
      unitPrice.map { $0.value * Decimal(litresPerUnit) / Decimal(priceFactor) }
    )
  }

  static func rows(from fragments: [Fragment]) -> [String] {
    var rows: [[Fragment]] = []
    for fragment in fragments.sorted(by: { $0.bounds.midY > $1.bounds.midY }) {
      if let index = rows.firstIndex(where: { row in
        guard let anchor = row.first else { return false }
        let overlap = anchor.bounds.intersection(fragment.bounds)
        return !overlap.isNull && overlap.height >= min(anchor.bounds.height, fragment.bounds.height) / 2
          || abs(anchor.bounds.midY - fragment.bounds.midY) <= max(anchor.bounds.height, fragment.bounds.height) / 2
      }) {
        rows[index].append(fragment)
      } else {
        rows.append([fragment])
      }
    }
    return rows.map { $0.sorted { $0.bounds.minX < $1.bounds.minX }.map(\.text).joined(separator: " ") }
  }

  private static func matches(_ text: String, pattern: String) -> Bool {
    text.range(of: pattern, options: .regularExpression) != nil
  }

  private static func isLabel(_ text: String) -> Bool {
    matches(text, pattern: price) || matches(text, pattern: total)
      || matches(text, pattern: quantity) || unit(in: text) != nil
  }

  private static func standaloneValue(in rows: [String], at index: Int) -> Decimal? {
    guard rows.indices.contains(index),
          matches(rows[index], pattern: #"^\s*[€$£]?\s*[0-9]+(?:[.,][0-9]+)?\s*$"#) else { return nil }
    return values(in: rows[index]).first
  }

  private static func unit(in text: String) -> Volume? {
    guard let range = text.range(of: volume, options: .regularExpression) else { return nil }
    return text[range].hasPrefix("g") ? .gallons : .litres
  }

  private static func values(in text: String) -> [Decimal] {
    number?.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
      guard let range = Range(match.range, in: text),
            let value = Decimal(string: text[range].replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")),
            value > 0 else { return nil }
      return value
    } ?? []
  }
}
