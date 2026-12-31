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
    let decimalPlaces: Int
  }

  private static let volume = #"(?<!\p{L})(lit(?:er|re|ro)s?|ltrs?|l|ℓ|gal(?:lons?)?)(?!\p{L})"#
  private static let price = #"(?:\b(?:unit price|price per unit|prix unitaire|prix au litre|preis (?:pro|je) liter|literpreis|cena za litr|prijs per liter|precio (?:por litro|unitario)|prezzo (?:al litro|unitario)|preço (?:por litro|unitário)|pris per liter|cena za liter)\b|(?:/\s*|\bper\s+)"# + volume + ")"
  private static let minorCurrency = #"\b(?:pence|cents?)\b|\bp\s*/|[0-9]p\s*/|¢"#
  private static let total = #"\b(total|sale|amount due|gesamt(?:betrag)?|betrag|totaal|razem|importo|importe|montant|totale|celkem|suma|belopp|beløb)\b"#
  private static let quantity = #"\b(quantity|volume|volym|abgabe|menge|hoeveelheid|ilość|quantité|cantidad|quantità|quantidade|množství|mængde|mängd)\b"#
  private static let notice = #"\b(?:vmin|minimum|minsta)\b|°\s*c"#
  private static let number = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,-])[0-9]+(?:[.,][0-9]+)?(?![\p{N}.,])"#)

  private let quantity: Reading?
  private let unitPrice: Reading?
  let matchesSaleTotal: Bool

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
      guard !Self.matches(row, pattern: Self.notice) else { return nil }
      let field = Self.field(in: row)
      let values = Self.values(in: row)
      let valueIndex: Int
      if values.isEmpty, field != .unlabeled {
        guard lines[index].bounds.isEmpty else { return nil }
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
                       decimalPlaces: Self.decimalPlaces(in: rows[valueIndex]))
    }

    let quantities = candidates.filter { $0.field == .quantity }
    let totals = candidates.filter { $0.field == .total }
    let verified = Self.verifiedSale(quantities: quantities, totals: totals, candidates: candidates)
    let selectedQuantity = verified.quantity ?? Self.unique(quantities)
    quantity = selectedQuantity?.reading
    unitPrice = verified.price?.reading ?? Self.selectPrice(from: candidates, quantity: selectedQuantity)?.reading
    matchesSaleTotal = verified.quantity != nil && verified.price != nil
  }

  private static func field(in row: String) -> Field {
    if matches(row, pattern: price) { return .unitPrice }
    if matches(row, pattern: total) || matches(row, pattern: #"^\s*(?:kr|euro)(?:\s|$)|[0-9]\s+(?:kr|euro)\s*$"#) { return .total }
    if matches(row, pattern: quantity) || unit(in: row) != nil { return .quantity }
    if matches(row, pattern: minorCurrency) { return .unitPrice }
    return .unlabeled
  }

  private static func unique(_ candidates: [Candidate]) -> Candidate? {
    guard Set(candidates.map(\.reading.value)).count == 1,
          Set(candidates.compactMap(\.reading.volume)).count <= 1 else { return nil }
    let specified = candidates.filter { $0.reading.volume != nil }
    return (specified.isEmpty ? candidates : specified).max { $0.bounds.height < $1.bounds.height }
  }

  private static func agreesWithTotal(quantity: Candidate, price: Candidate, total: Candidate) -> Bool {
    let quantityUnit = quantity.reading.volume ?? price.reading.volume
    let priceUnit = price.reading.volume ?? quantityUnit
    let factor = Decimal((quantityUnit?.litresPerUnit ?? 1) / (priceUnit?.litresPerUnit ?? 1))
    let calculated = quantity.reading.value * price.reading.value * factor
    return abs(calculated - total.reading.value) <= Decimal(2) / 100
  }

  private static func verifiedSale(
    quantities: [Candidate], totals: [Candidate], candidates: [Candidate]
  ) -> (quantity: Candidate?, price: Candidate?) {
    let aligned = candidates.filter { candidate in
      candidate.field == .unlabeled && !candidate.bounds.isEmpty && totals.contains { total in
        let candidateBounds = candidate.bounds
        let totalBounds = total.bounds
        return candidateBounds.midY < totalBounds.midY
          && totalBounds.midY - candidateBounds.midY <= 2 * totalBounds.height
          && candidateBounds.minX < totalBounds.maxX && totalBounds.minX < candidateBounds.maxX
          && candidateBounds.height >= totalBounds.height * 0.5
      }
    }
    let volumes = (quantities + aligned).flatMap { variants($0, divisor: 100) }
    let totals = totals.flatMap { variants($0, divisor: 100) }
    let prices = candidates.flatMap { candidate -> [Candidate] in
      switch candidate.field {
      case .unitPrice:
        return variants(candidate, divisor: 10)
      case .unlabeled:
        guard candidate.reading.value >= 10 else { return [candidate] }
        let scaled = scaled(candidate, by: 100)
        return candidate.decimalPlaces == 0 ? [scaled, Self.scaled(scaled, by: 10)] : [scaled]
      default:
        return []
      }
    }
    let pairs = volumes.flatMap { quantity in
      prices.compactMap { price in
        guard price.bounds.isEmpty || price.bounds != quantity.bounds,
              totals.contains(where: {
                ($0.bounds.isEmpty || ($0.bounds != price.bounds && $0.bounds != quantity.bounds))
                  && agreesWithTotal(quantity: quantity, price: price, total: $0)
              }) else {
          return nil as (Candidate, Candidate)?
        }
        return (quantity, price)
      }
    }
    if !pairs.isEmpty {
      return (unique(pairs.map(\.0)), unique(pairs.map(\.1)))
    }

    let recovered = totals.flatMap { total in
      prices.filter { $0.field == .unitPrice }.compactMap { price in
        recoveredQuantity(from: quantities, total: total, price: price).map { ($0, price) }
      }
    }
    return (unique(recovered.map(\.0)), unique(recovered.map(\.1)))
  }

  private static func recoveredQuantity(from quantities: [Candidate], total: Candidate, price: Candidate) -> Candidate? {
    guard !total.bounds.isEmpty, price.reading.value >= 1, total.reading.volume == nil else { return nil }
    let estimate = rounded(total.reading.value / price.reading.value, places: 2)
    guard estimate > 0 else { return nil }
    let difference = abs(estimate * price.reading.value - total.reading.value)
    guard difference <= Decimal(5) / 1000 else { return nil }
    let expected = String(NSDecimalNumber(decimal: estimate * 100).intValue)
    guard let nearby = quantities.first(where: { quantity in
      guard quantity.reading.volume == price.reading.volume || price.reading.volume == nil,
            distance(quantity.bounds, total.bounds) <= total.bounds.height * 2 else { return false }
      let observed = String(NSDecimalNumber(decimal: quantity.reading.value * (quantity.decimalPlaces == 0 ? 1 : 100)).intValue)
      return observed.count == expected.count && zip(observed, expected).filter { $0 != $1 }.count == 1
    }) else { return nil }
    return Candidate(reading: Reading(value: estimate, volume: nearby.reading.volume),
                     field: .quantity, bounds: nearby.bounds, decimalPlaces: 2)
  }

  private static func variants(_ candidate: Candidate, divisor: Decimal) -> [Candidate] {
    guard !candidate.bounds.isEmpty, candidate.reading.value >= 10,
          candidate.decimalPlaces == 0 else { return [candidate] }
    return [candidate, scaled(candidate, by: divisor)]
  }

  private static func scaled(_ candidate: Candidate, by divisor: Decimal) -> Candidate {
    Candidate(reading: Reading(value: candidate.reading.value / divisor, volume: candidate.reading.volume),
              field: candidate.field, bounds: candidate.bounds, decimalPlaces: candidate.decimalPlaces)
  }

  private static func rounded(_ value: Decimal, places: Int) -> Decimal {
    var value = value
    var result = Decimal()
    NSDecimalRound(&result, &value, places, .plain)
    return result
  }

  private static func selectPrice(from candidates: [Candidate], quantity: Candidate?) -> Candidate? {
    let prices = candidates.filter { $0.field == .unitPrice }
    guard let quantity else { return unique(prices) }
    guard !quantity.bounds.isEmpty else { return unique(prices) }
    let nearby = prices.filter { candidate in
      let height = max(candidate.bounds.height, quantity.bounds.height)
      return distance(candidate.bounds, quantity.bounds) <= 4 * height
        && candidate.bounds.height >= quantity.bounds.height * 0.6
    }
    guard let largest = nearby.max(by: { $0.bounds.height < $1.bounds.height }) else {
      if let labeled = unique(prices.filter({ distance($0.bounds, quantity.bounds) <= 4 * quantity.bounds.height })) {
        return labeled
      }
      return unique(candidates.filter { candidate in
        let bounds = candidate.bounds
        let height = quantity.bounds.height
        return candidate.field == .unlabeled
          && candidate.decimalPlaces == 3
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

}

nonisolated extension PumpReading {
  private static func lines(from fragments: [Fragment]) -> [Fragment] {
    let fragments = fragments.filter { !matches($0.text.lowercased(), pattern: notice) }
    let labels = fragments.filter {
      values(in: $0.text).isEmpty && isLabel($0.text.lowercased())
    }
    let numerals = fragments.filter { standaloneValue(in: [$0.text], at: 0) != nil }
    let labeled = labels.compactMap { label -> Fragment? in
      let role = field(in: label.text.lowercased())
      let nearest = numerals.compactMap { numeral -> (Fragment, CGFloat)? in
        let height = max(label.bounds.height, numeral.bounds.height)
        let offset = abs(label.bounds.midY - numeral.bounds.midY)
        let gap = distance(label.bounds, numeral.bounds)
        let aligned = offset <= height * 0.45 && gap <= height * 10
        let stacked = role == .unitPrice && gap <= height * 2
          && label.bounds.minX < numeral.bounds.maxX && numeral.bounds.minX < label.bounds.maxX
        guard aligned || stacked else { return nil }
        return (numeral, gap + offset * 4)
      }.min { $0.1 < $1.1 }?.0
      return nearest.map { Fragment(text: label.text + " " + $0.text, bounds: $0.bounds) }
    }
    return (fragments + labeled).sorted { $0.bounds.midY > $1.bounds.midY }
  }

  private static func matches(_ text: String, pattern: String) -> Bool {
    text.range(of: pattern, options: .regularExpression) != nil
  }

  private static func isLabel(_ text: String) -> Bool {
    field(in: text) != .unlabeled && !matches(text, pattern: notice)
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

  private static func decimalPlaces(in text: String) -> Int {
    guard let range = text.range(of: #"[.,][0-9]+"#, options: .regularExpression) else { return 0 }
    return text[range].count - 1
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
