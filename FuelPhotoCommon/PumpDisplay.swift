//
//  PumpDisplay.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import CoreGraphics
import Foundation

nonisolated struct PumpDisplay {
  typealias Observation = PumpPhotoScanner.TextObservation

  let currency: String?
  let priceScale: Decimal
  let total: Row
  let volume: Row
  let prices: [Row]
  let lightDigits: Bool

  struct Row {
    let area: CGRect
    let candidates: [String]
    var alternatives: [Observation] = []

    init(_ area: CGRect, _ observation: Observation? = nil) {
      self.area = area
      candidates = observation?.candidates ?? []
    }

    func values(scale: Decimal) -> Set<Decimal> {
      let length = candidates.first?.filter(\.isNumber).count
      let other = alternatives.flatMap { Row($0.bounds, $0).values(scale: scale) }
      return Set(other).union(candidates.compactMap { text in
        guard text.filter(\.isNumber).count == length else { return nil }
        let compact = text.lowercased()
          .replacingOccurrences(of: #"^/ "#, with: "1", options: .regularExpression)
          .replacingOccurrences(of: " ", with: "")
        guard compact.range(of: #"^[€£]?[0-9]+([.,][0-9]+)?(€|l|€/l|£|cent|euro)?$"#, options: .regularExpression) != nil,
              let digits = Decimal(string: compact.filter(\.isNumber)), digits > 0 else { return nil }
        if let separator = compact.firstIndex(where: { $0 == "." || $0 == "," }) {
          let places = compact[separator...].filter(\.isNumber).count
          if [1, 3].contains(places) && scale == 1_000 { return digits / scale }
          guard places == 2 && scale == 100 else { return nil }
        }
        return digits / scale
      })
    }
  }

  private struct Layout {
    let observations: [Observation]
    let numeric: [Observation]

    init(_ observations: [Observation]) {
      self.observations = observations
      numeric = observations.filter { $0.text.filter(\.isNumber).count >= 2 }
    }

    func label(_ names: String...) -> CGRect? {
      observations.first { names.contains($0.text) }?.bounds
    }

    var currencyForSale: String? {
      if label("euro", "importo €", "€ al litro") != nil || numeric.contains(where: { $0.text.hasSuffix(" euro") }) { return "EUR" }
      if label("fr", "fr/l") != nil { return "CHF" }
      if label("pence per litre", "this sale £", "sale £") != nil { return "GBP" }
      if label("this") != nil, label("price per") != nil, label("litre") != nil,
         observations.contains(where: { $0.text.hasPrefix("sale") && $0.candidates.contains { $0.contains("£") } }) {
        return "GBP"
      }
      return label("sale €") != nil ? "EUR" : nil
    }

    func beside(_ box: CGRect, left: Bool) -> Observation? {
      func distance(_ box2: CGRect) -> CGFloat {
        abs(box2.midY - box.midY) + abs(box2.midX - box.midX) * 0.3
      }
      return numeric.filter {
        (left ? $0.bounds.maxX <= box.minX : $0.bounds.minX >= box.maxX)
          && abs($0.bounds.midY - box.midY) <= max(box.height, $0.bounds.height) * 0.72
      }.min { distance($0.bounds) < distance($1.bounds) }
    }
  }

  init?(_ observations: [Observation]) {
    let layout = Layout(observations)
    guard let display = Self(rightLabels: layout) ?? Self(inline: layout) ?? Self(leftLabels: layout) ?? Self(francs: layout) else { return nil }
    self = display
  }

  private init?(francs layout: Layout) {
    guard let price = layout.numeric.first(where: { $0.text.hasPrefix("fr/l ") }),
          let pair = layout.numeric.first(where: {
            $0.bounds.midY > price.bounds.midY && $0.bounds.height > price.bounds.height * 2
              && abs($0.bounds.midX - price.bounds.midX) < price.bounds.width
          }) else { return nil }
    let box = pair.bounds
    total = Row(CGRect(x: box.minX, y: box.midY, width: box.width, height: box.height / 2))
    volume = Row(CGRect(x: box.minX, y: box.minY, width: box.width, height: box.height / 2))
    let numbers = price.candidates.map { String($0.dropFirst(5)) }
    prices = [Row(price.bounds, Observation(candidates: numbers, bounds: price.bounds))]
    currency = "CHF"
    priceScale = 1_000
    lightDigits = false
  }

  private init?(rightLabels layout: Layout) {
    guard let price = layout.label("cent per litre", "cents per litre", "kr/l"),
          let sale = layout.label("this sale", "kr", "kroner"),
       let litres = layout.label("litres", "liters", "liter", "l") ?? layout.label("kr/l").map({ _ in
         sale.offsetBy(dx: 0, dy: (price.midY - sale.midY) * 0.43)
       }),
       let amount = layout.beside(sale, left: true), let fuel = layout.beside(litres, left: true),
       amount.bounds.midY > fuel.bounds.midY, fuel.bounds.midY > price.midY,
       let unit = layout.numeric.filter({
         $0.bounds.midY < price.minY && price.minY - $0.bounds.maxY <= 0.12
           && $0.bounds.maxX > price.minX && $0.bounds.minX < price.maxX
       }).max(by: { $0.bounds.midY < $1.bounds.midY }) else { return nil }
    let nordic = layout.label("kr/l") != nil
    let text = layout.observations.map(\.text).joined(separator: " ")
    if nordic {
      let swedish = text.contains("välkommen") || text.contains("förskott") || text.contains("tankning")
      let norwegian = text.contains("drivstoff") || text.contains("velg betalingsform")
      currency = swedish == norwegian ? nil : swedish ? "SEK" : "NOK"
    } else {
      currency = layout.label("€", "euro") != nil || text.contains("nsai") ? "EUR" : nil
    }
    priceScale = nordic ? 100 : 1_000
    lightDigits = false
    total = Row(amount.bounds, amount)
    volume = Row(fuel.bounds, fuel)
    prices = [Row(unit.bounds, unit)]
  }

  private init?(inline layout: Layout) {
    guard let price = layout.numeric.first(where: { $0.text.contains("€/l") }),
              let fuel = layout.numeric.first(where: { $0.text.hasSuffix("l") && $0.bounds.midY > price.bounds.midY }),
              let sale = layout.numeric.first(where: { $0.text.hasSuffix("€") && $0.bounds.midY > fuel.bounds.midY }) else { return nil }
    currency = "EUR"
    priceScale = 1_000
    lightDigits = true
    func inline(_ observation: Observation, fraction: CGFloat) -> Row {
      var box = observation.bounds
      box.size.width *= fraction
      return Row(box, observation)
    }
    total = inline(sale, fraction: 0.83)
    volume = inline(fuel, fraction: 0.81)
    prices = [inline(price, fraction: 0.62)]
  }

  private init?(leftLabels layout: Layout) {
    guard let sale = layout.label("betrag", "fr", "importo €", "this sale £", "this sale f", "sale £", "sale f", "sale €"),
          let litres = layout.label("abgabe", "l", "litri", "litres"),
          let price = layout.label("preis je liter", "fr/l", "€ al litro", "pence per litre", "price per"),
          sale.midY > litres.midY else { return nil }
    // Vision may merge both rows into one observation. The printed labels give their spacing.
    let gap = sale.midY - litres.midY
    let grades = layout.label("price per") != nil
    let german = layout.label("betrag") != nil
    let amount = layout.beside(sale, left: false)
    let fuel = layout.beside(litres, left: false)
    let unit = layout.beside(price, left: false)
    let rightLabel = layout.label("euro", "liter")?.minX
    let edge = rightLabel ?? fuel?.bounds.maxX ?? amount?.bounds.maxX ?? unit?.bounds.maxX
    guard let edge else { return nil }
    let start = max(litres.maxX, sale.maxX) + gap * 0.2
    let padding: CGFloat = german ? -0.10 : grades ? 0.08 : 0.02
    let end = edge + (layout.label("pence per litre") != nil ? (fuel == nil ? -0.15 : 0.3) : padding) * gap
    guard end > start else { return nil }
    func row(_ center: CGFloat, _ observation: Observation?) -> Row {
      let area = CGRect(x: start, y: center - gap / 2, width: end - start, height: gap)
      var row = Row(area, observation.flatMap { $0.bounds.height < 1.5 * gap ? $0 : nil })
      row.alternatives = layout.numeric.filter {
        $0.bounds.height < 1.6 * gap && abs($0.bounds.midY - center) < gap * 0.4
          && area.contains(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY))
      }
      return row
    }
    currency = layout.currencyForSale
    priceScale = 1_000
    lightDigits = grades
    total = row(grades ? amount?.bounds.midY ?? sale.midY : sale.midY, amount)
    volume = row(grades ? fuel?.bounds.midY ?? litres.midY : litres.midY, fuel)
    if grades {
      prices = layout.numeric.filter {
        $0.bounds.minX >= edge && $0.bounds.midX < price.minX
          && $0.bounds.midY < sale.midY + gap && $0.bounds.midY > litres.midY - gap
      }.map { Row($0.bounds, $0) }
    } else if let unit {
      var area = unit.bounds
      if unit.text.filter(\.isNumber).count < 4 {
        let width = max(area.width, gap * 0.72)
        area.origin.x = area.maxX - width
        area.size.width = width
      }
      prices = [Row(area, unit)]
    } else {
      return nil
    }
  }
}

nonisolated extension PumpDisplay {
  func supports(_ result: PumpReading) -> Bool {
    guard result.quantityUnit == .litres || result.priceUnit == .litres,
          let amount = result.observedTotal, result.matchesSaleTotal(amount),
          currency == nil || result.currencyCode == currency else { return false }
    let evidence = [
      volume.values(scale: 100).contains(result.quantity),
      prices.contains { $0.values(scale: priceScale).contains(result.unitPrice) },
      total.values(scale: 100).contains(amount)
    ]
    return evidence.filter { $0 }.count >= 2
  }

  func reading(
    refineTotal: (CGRect) -> [Decimal] = { _ in [] }, image: CGImage? = nil
  ) -> PumpReading? {
    var totals = total.values(scale: 100).union(refineTotal(total.area))
    var quantities = volume.values(scale: 100)
    var rates = Set(prices.flatMap { $0.values(scale: priceScale) })
    let originalQuantities = quantities
    let originalRates = rates

    func matches(recovered: Bool = false) -> [PumpReading] {
      var results = [PumpReading]()
      for quantity in quantities where quantity > 0 && quantity <= 150 {
        for rate in rates where (priceScale == 100 ? 5...40 : 0.5...4).contains(rate) {
          let reading = PumpReading(
            quantity: quantity, unitPrice: rate, quantityUnit: .litres, priceUnit: .litres, currencyCode: currency
          )
          let matching = totals.filter { reading.matchesSaleTotal($0) }
          let rounded = matching.filter { abs(quantity * rate - $0) <= Decimal(5) / 1_000 }
          for amount in rounded.isEmpty ? matching : rounded {
            let originalPair = originalQuantities.contains(quantity) && originalRates.contains(rate)
            if recovered && !originalPair && abs(quantity * rate - amount) > Decimal(5) / 1_000 { continue }
            var result = reading
            result.observedTotal = amount
            result.observedQuantity = volume.candidates.first
            result.observedUnitPrice = prices.first { $0.values(scale: priceScale).contains(rate) }?.candidates.first
            result.source = recovered ? "sevenSegment" : "vision"
            result.needsReview = true
            results.append(result)
          }
        }
      }
      return results
    }
    let initial = matches()
    guard initial.isEmpty, let image else { return initial.count == 1 ? initial.first : nil }
    if lightDigits && !rates.contains(where: { (0.5...4).contains($0) }) { return nil }
    totals.formUnion(reread(total, scale: 100, in: image))
    quantities.formUnion(reread(volume, scale: 100, in: image))
    if prices.count == 1, let price = prices.first { rates.formUnion(reread(price, scale: priceScale, in: image)) }
    let cropped = matches(recovered: true)
    if !cropped.isEmpty {
      guard cropped.count == 1, var result = cropped.first else { return nil }
      result.source = "vision"
      return result
    }

    totals.formUnion(digits(total, in: image, scale: 100, lengths: 4...6))
    quantities.formUnion(digits(volume, in: image, scale: 100, lengths: 4...5))
    let supported = matches(recovered: true)
    guard supported.isEmpty else { return supported.count == 1 ? supported.first : nil }
    if prices.count == 1, let price = prices.first {
      rates.formUnion(digits(price, in: image, scale: priceScale, lengths: 4...4))
    }
    let refined = matches(recovered: true)
    return refined.count == 1 ? refined.first : nil
  }

  private func reread(_ row: Row, scale: Decimal, in image: CGImage) -> Set<Decimal> {
    guard !total.candidates.isEmpty || !volume.candidates.isEmpty || prices.contains(where: { !$0.candidates.isEmpty })
    else { return [] }
    var values = Set<Decimal>()
    let areas = [row.area, row.area.insetBy(dx: -row.area.width * 0.12, dy: 0)] + row.alternatives.prefix(2).map(\.bounds)
    for area in areas {
      guard !Task.isCancelled, let crop = Self.crop(area, from: image) else { continue }
      let observations = PumpPhotoScanner.recognizeText(in: crop)
      if observations.count == 1, let number = observations.first {
        values.formUnion(Row(area, number).values(scale: scale))
      }
    }
    return values
  }

  private func digits(_ row: Row, in image: CGImage, scale: Decimal, lengths: ClosedRange<Int>) -> Set<Decimal> {
    let area = row.area
    var candidates = Set<Decimal>()
    let isPrice = row.area == prices.first?.area
    let margins: [CGFloat] = isPrice ? [-0.2, -0.045, 0, 0.05] : [lightDigits || row.candidates.isEmpty ? 0 : -0.035]
    for margin in margins {
      for offset in [-0.16, -0.08, 0, 0.08, 0.16] {
        for size in [0.9, 1, 1.12] {
          let bounds = area.insetBy(dx: area.width * margin, dy: area.height * (1 - size) / 2)
            .offsetBy(dx: isPrice && margin < -0.1 ? area.width * margin * 0.8 : 0, dy: 0)
            .offsetBy(dx: 0, dy: area.height * offset)
          guard !Task.isCancelled, let crop = Self.crop(bounds, from: image) else { continue }
          for digits in PumpDigits.read(crop, light: lightDigits) where lengths.contains(digits.count) {
            if let value = Decimal(string: digits) { candidates.insert(value / scale) }
          }
        }
      }
    }
    return candidates
  }

  static func crop(_ area: CGRect, from image: CGImage) -> CGImage? {
    let width = CGFloat(image.width)
    let height = CGFloat(image.height)
    let pixels = CGRect(
      x: area.minX * width, y: (1 - area.maxY) * height, width: area.width * width, height: area.height * height
    ).integral
    return image.cropping(to: pixels)
  }
}
