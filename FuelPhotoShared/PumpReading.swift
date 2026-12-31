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

  private enum Field {
    case quantity
    case unitPrice
    case total
    case unlabeled
  }

  private struct Candidate {
    let reading: Reading
    let field: Field
    let bounds: CGRect
    let hasThreeDecimalPlaces: Bool
  }

  private static let volume = #"(?<!\p{L})(lit(?:er|re|ro)s?|ltrs?|l|ℓ|gal(?:lons?)?)(?!\p{L})"#
  private static let price = #"(?:\b(?:unit price|price per unit|prix unitaire|prix au litre|preis pro liter|literpreis|cena za litr|prijs per liter|precio (?:por litro|unitario)|prezzo (?:al litro|unitario)|preço (?:por litro|unitário)|pris per liter|cena za liter)\b|(?:/\s*|\bper\s+)"# + volume + ")"
  private static let minorCurrency = #"\b(?:pence|cents?)\b|\bp\s*/|[0-9]p\s*/|¢"#
  private static let total = #"\b(total|sale|amount due|gesamt(?:betrag)?|betrag|totaal|razem|importo|importe|montant|totale|celkem|suma|belopp|beløb)\b"#
  private static let quantity = #"\b(quantity|volume|menge|hoeveelheid|ilość|quantité|cantidad|quantità|quantidade|množství|mængde|mängd)\b"#
  private static let number = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,-])[0-9]+(?:[.,][0-9]+)?(?![\p{N}.,])"#)

  private let quantity: Reading?
  private let unitPrice: Reading?

  init(rows: [String]) {
    self.init(lines: rows.map { Fragment(text: $0, bounds: .zero) })
  }

  init(fragments: [Fragment]) {
    self.init(lines: Self.lines(from: fragments))
  }

  private init(lines: [Fragment]) {
    let rows = lines.map { $0.text.lowercased() }
    let labels = rows.indices.filter { Self.values(in: rows[$0]).isEmpty && Self.isLabel(rows[$0]) }
    let above = labels.count { Self.neighbor(of: $0, offset: -1, rows: rows, lines: lines) != nil }
    let below = labels.count { Self.neighbor(of: $0, offset: 1, rows: rows, lines: lines) != nil }
    let candidates: [Candidate] = rows.indices.compactMap { index in
      let row = rows[index]
      let field = Self.field(in: row)
      let values = Self.values(in: row)
      let valueIndex: Int
      if values.isEmpty, field != .unlabeled {
        let previous = Self.neighbor(of: index, offset: -1, rows: rows, lines: lines)
        let next = Self.neighbor(of: index, offset: 1, rows: rows, lines: lines)
        let neighbor = above > below ? previous : below > above ? next
          : previous == nil || next == nil ? previous ?? next : nil
        guard let neighbor else { return nil }
        valueIndex = neighbor
      } else {
        valueIndex = index
      }
      let amounts = valueIndex == index ? values : Self.values(in: rows[valueIndex])
      guard amounts.count == 1, let value = amounts.first else { return nil }
      if field == .unlabeled, Self.standaloneValue(in: rows, at: index) == nil { return nil }
      let amount = field == .unitPrice && Self.matches(row, pattern: Self.minorCurrency) ? value / 100 : value
      return Candidate(reading: Reading(value: amount, volume: Self.unit(in: row)),
                       field: field, bounds: lines[valueIndex].bounds,
                       hasThreeDecimalPlaces: Self.matches(rows[valueIndex], pattern: #"[.,][0-9]{3}(?![0-9])"#))
    }

    let quantities = candidates.filter { $0.field == .quantity }
    let total = Self.unique(candidates.filter { $0.field == .total })
    let prices = candidates.filter { $0.field == .unitPrice }
    let verifiedQuantities = quantities.filter { quantity in
      guard let total else { return false }
      return prices.contains { Self.agreesWithTotal(quantity: quantity, price: $0, total: total) }
    }
    let selectedQuantity = Self.unique(quantities) ?? Self.unique(verifiedQuantities)
    quantity = selectedQuantity?.reading
    unitPrice = Self.selectPrice(from: candidates, quantity: selectedQuantity, total: total)?.reading
  }

  private static func field(in row: String) -> Field {
    if matches(row, pattern: total) { return .total }
    if matches(row, pattern: price) { return .unitPrice }
    if matches(row, pattern: quantity) || unit(in: row) != nil { return .quantity }
    return .unlabeled
  }

  private static func unique(_ candidates: [Candidate]) -> Candidate? {
    guard Set(candidates.map(\.reading)).count == 1 else { return nil }
    return candidates.max { $0.bounds.height < $1.bounds.height }
  }

  private static func agreesWithTotal(quantity: Candidate, price: Candidate, total: Candidate) -> Bool {
    let quantityUnit = quantity.reading.volume ?? price.reading.volume
    let priceUnit = price.reading.volume ?? quantityUnit
    let factor = Decimal((quantityUnit?.litresPerUnit ?? 1) / (priceUnit?.litresPerUnit ?? 1))
    let calculated = quantity.reading.value * price.reading.value * factor
    return abs(calculated - total.reading.value) <= Decimal(2) / 100
  }

  private static func selectPrice(from candidates: [Candidate], quantity: Candidate?, total: Candidate?) -> Candidate? {
    let prices = candidates.filter { $0.field == .unitPrice }
    guard let quantity else { return unique(prices) }
    if let total {
      let matches = candidates.filter { candidate in
        (candidate.field == .unitPrice || candidate.field == .unlabeled)
          && agreesWithTotal(quantity: quantity, price: candidate, total: total)
      }
      if let verified = unique(matches.filter({ $0.field == .unitPrice })) ?? unique(matches) {
        return verified
      }
    }

    guard !quantity.bounds.isEmpty else { return unique(prices) }
    let nearby = prices.filter { candidate in
      let height = max(candidate.bounds.height, quantity.bounds.height)
      return distance(candidate.bounds, quantity.bounds) <= 4 * height
        && candidate.bounds.height >= quantity.bounds.height * 0.6
    }
    guard let largest = nearby.max(by: { $0.bounds.height < $1.bounds.height }) else {
      return unique(candidates.filter { candidate in
        let bounds = candidate.bounds
        let height = quantity.bounds.height
        return candidate.field == .unlabeled
          && candidate.hasThreeDecimalPlaces
          && abs(bounds.midY - quantity.bounds.midY) <= height / 3
          && bounds.height >= height * 0.75
          && distance(bounds, quantity.bounds) <= 2 * height
      })
    }
    return unique(nearby.filter { $0.bounds.height >= largest.bounds.height * 0.75 })
  }

  private static func distance(_ lhs: CGRect, _ rhs: CGRect) -> CGFloat {
    let horizontal = max(0, lhs.minX - rhs.maxX, rhs.minX - lhs.maxX)
    let vertical = max(0, lhs.minY - rhs.maxY, rhs.minY - lhs.maxY)
    return hypot(horizontal, vertical)
  }

  private static func neighbor(of index: Int, offset: Int, rows: [String], lines: [Fragment]) -> Int? {
    let other = index + offset
    guard standaloneValue(in: rows, at: other) != nil else { return nil }
    let label = lines[index].bounds
    let value = lines[other].bounds
    guard label.isEmpty || distance(label, value) <= 2 * max(label.height, value.height) else { return nil }
    return other
  }

  func converted(litresPerUnit: Double) -> (quantity: Double?, price: Decimal?) {
    let quantityFactor = (quantity?.volume ?? unitPrice?.volume)?.litresPerUnit ?? litresPerUnit
    let priceFactor = (unitPrice?.volume ?? quantity?.volume)?.litresPerUnit ?? litresPerUnit
    return (
      quantity.map { NSDecimalNumber(decimal: $0.value).doubleValue * quantityFactor / litresPerUnit },
      unitPrice.map { $0.value * Decimal(litresPerUnit) / Decimal(priceFactor) }
    )
  }

  private static func lines(from fragments: [Fragment]) -> [Fragment] {
    var rows: [[Fragment]] = []
    for fragment in fragments.sorted(by: { $0.bounds.midY > $1.bounds.midY }) {
      if let index = rows.firstIndex(where: { row in
        guard let anchor = row.first else { return false }
        let overlap = min(anchor.bounds.maxY, fragment.bounds.maxY) - max(anchor.bounds.minY, fragment.bounds.minY)
        return overlap >= min(anchor.bounds.height, fragment.bounds.height) / 2
          || abs(anchor.bounds.midY - fragment.bounds.midY) <= min(anchor.bounds.height, fragment.bounds.height) / 2
      }) {
        rows[index].append(fragment)
      } else {
        rows.append([fragment])
      }
    }
    return rows.flatMap { row -> [Fragment] in
      var groups: [[Fragment]] = []
      for fragment in row.sorted(by: { $0.bounds.minX < $1.bounds.minX }) {
        if let previous = groups.last?.last,
           fragment.bounds.minX - previous.bounds.maxX <= 2 * max(previous.bounds.height, fragment.bounds.height),
           values(in: fragment.text).isEmpty || groups[groups.count - 1].allSatisfy({ values(in: $0.text).isEmpty }) {
          groups[groups.count - 1].append(fragment)
        } else {
          groups.append([fragment])
        }
      }
      return groups.map { group in
        let numericBounds = group.first { !values(in: $0.text).isEmpty }?.bounds
        let bounds = numericBounds ?? group.reduce(CGRect.null) { $0.union($1.bounds) }
        return Fragment(text: group.map(\.text).joined(separator: " "), bounds: bounds)
      }
    }.sorted { $0.bounds.midY > $1.bounds.midY }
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
