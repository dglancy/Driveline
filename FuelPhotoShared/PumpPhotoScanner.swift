//
//  PumpPhotoScanner.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

nonisolated struct PumpPhotoScan: Sendable {
  let image: Data
  let reading: PumpReading?
  let metadata: PumpPhotoMetadata
}

nonisolated enum PumpPhotoScanner {
  @concurrent
  static func scan(
    _ data: Data,
    extract: @Sendable (CGImage, PumpPhotoMetadata) async -> PumpReading? = extractReading(from:metadata:)
  ) async throws -> PumpPhotoScan {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] ?? [:]
    let metadata = PumpPhotoMetadata(properties: properties)
    guard let image = thumbnail(source, maxSize: 2400) else { throw CocoaError(.fileReadCorruptFile) }

    try Task.checkCancellation()
    let reading = await extract(image, metadata)
    try Task.checkCancellation()

    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
      throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return PumpPhotoScan(image: output as Data, reading: reading, metadata: metadata)
  }

  private static func extractReading(from image: CGImage, metadata: PumpPhotoMetadata) async -> PumpReading? {
    let observations = recognizeText(in: image)
    guard !Task.isCancelled else { return nil }
    if let reading = displayReading(from: observations) { return reading }
    if let reading = displayReading(from: observations, refineTotal: { rereadNumber(in: $0, from: image) }) {
      return reading
    }

    let lines = observations.compactMap { $0.candidates.first }
    return await PumpPhotoIntelligence.extract(from: image, metadata: metadata, recognizedLines: lines)
      ?? heuristicReading(from: lines)
  }

  struct TextObservation {
    let candidates: [String]
    let bounds: CGRect

    var text: String { candidates.first?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "" }

    var numbers: [Decimal] {
      candidates.compactMap { candidate in
        let value = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.range(of: #"\A[0-9]{1,9}(?:[.,][0-9]{1,6})?\z"#, options: .regularExpression) != nil,
              let number = Decimal(string: value.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")),
              number > 0 else { return nil }
        return number
      }
    }
  }

  private static func recognizeText(in image: CGImage) -> [TextObservation] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    let handler = VNImageRequestHandler(cgImage: image)
    guard (try? handler.perform([request])) != nil else { return [] }
    return (request.results ?? []).map {
      TextObservation(candidates: $0.topCandidates(4).map(\.string), bounds: $0.boundingBox)
    }
  }

  private static func rereadNumber(in bounds: CGRect, from image: CGImage) -> [Decimal] {
    guard !Task.isCancelled else { return [] }
    let area = bounds.insetBy(dx: -bounds.width * 0.07, dy: -bounds.height * 0.15)
    let width = CGFloat(image.width)
    let height = CGFloat(image.height)
    let pixels = CGRect(
      x: area.minX * width, y: (1 - area.maxY) * height, width: area.width * width, height: area.height * height
    ).integral
    guard let crop = image.cropping(to: pixels) else { return [] }
    let observations = recognizeText(in: crop)
    guard observations.count == 1, let observation = observations.first else { return [] }
    return observation.numbers
  }

  static func displayReading(
    from observations: [TextObservation], refineTotal: (CGRect) -> [Decimal] = { _ in [] }
  ) -> PumpReading? {
    guard observations.contains(where: { $0.text.contains("€") }),
          let saleLabel = observations.first(where: { $0.text == "this sale" }),
          let quantityLabel = observations.first(where: { ["litres", "liters"].contains($0.text) }),
          let priceLabel = observations.first(where: { ["cent per litre", "cents per litre"].contains($0.text) })
    else { return nil }

    let numeric = observations.filter { !$0.numbers.isEmpty }
    guard let sale = numberBeside(saleLabel.bounds, in: numeric),
          let volume = numberBeside(quantityLabel.bounds, in: numeric) else { return nil }

    let totals = Set(sale.numbers + refineTotal(sale.bounds))
    let prices = numeric.filter {
      $0.bounds.midY < priceLabel.bounds.minY
        && priceLabel.bounds.minY - $0.bounds.maxY <= 0.12
        && $0.bounds.maxX > priceLabel.bounds.minX && $0.bounds.minX < priceLabel.bounds.maxX
    }.max { $0.bounds.midY < $1.bounds.midY }?.numbers ?? []

    var match: PumpReading?
    let centCandidates = Set(prices + prices.filter { $0 >= 1_000 }.map { $0 / 10 })
    for quantity in Set(volume.numbers) {
      for cents in centCandidates {
        let reading = PumpReading(
          quantity: quantity, unitPrice: cents / 100, quantityUnit: .litres, priceUnit: .litres,
          currencyCode: "EUR", source: "vision", needsReview: true
        )
        let matchingTotals = totals.filter { reading.matchesSaleTotal($0) }
        guard !matchingTotals.isEmpty else { continue }
        guard matchingTotals.count == 1, let total = matchingTotals.first else { return nil }
        guard let validated = reading.reconcilingSale(total, totalHasDecimal: true),
              validated.quantity == quantity, validated.unitPrice == reading.unitPrice else { continue }
        guard match == nil else { return nil }
        var result = reading
        result.observedTotal = total
        match = result
      }
    }
    return match
  }

  private static func numberBeside(_ label: CGRect, in observations: [TextObservation]) -> TextObservation? {
    observations.filter {
      $0.bounds.maxX <= label.minX
        && abs($0.bounds.midY - label.midY) <= max(label.height, $0.bounds.height) / 2
    }.max { $0.bounds.maxX < $1.bounds.maxX }
  }

  static func heuristicReading(from recognizedLines: [String]) -> PumpReading? {
    let lines = recognizedLines.map { $0.lowercased() }.filter { !$0.contains("minimum delivery") }
    let price = labelledValue(in: lines, label: #"price per|/\s*(?:l|gal)\b"#)
    let quantity = labelledValue(in: lines.filter { $0 != price?.line }, label: #"quantity|volume|\d\s*(?:l|litres?|liters?|(?:uk\s*)?gal)\b"#)
    guard let price, let quantity else { return nil }
    let total = labelledValue(in: lines, label: #"total|sale"#)?.value
    let unit: PumpReading.Volume? = if quantity.line.contains("uk gal") || price.line.contains("uk gal") {
      .imperialGallons
    } else if quantity.line.contains("gal") || price.line.contains("gal") {
      .gallons
    } else if quantity.line.range(of: #"\b(?:l|litres?|liters?)\b"#, options: .regularExpression) != nil
      || price.line.contains("/l") {
      .litres
    } else {
      nil
    }
    let text = lines.joined(separator: " ")
    let code = Locale.Currency.isoCurrencies.map { $0.identifier }.first {
      text.range(of: "\\b\($0.lowercased())\\b", options: .regularExpression) != nil
    } ?? (text.contains("€") ? "EUR" : text.contains("£") ? "GBP" : nil)
    let reading = PumpReading(
      quantity: quantity.value, unitPrice: price.value, quantityUnit: unit, priceUnit: unit,
      currencyCode: code
    )
    guard var result = reading.reconcilingSale(total, totalHasDecimal: true) else { return nil }
    result.observedTotal = total
    result.source = "vision"
    result.needsReview = true
    return result
  }

  private static func labelledValue(in lines: [String], label: String) -> (value: Decimal, line: String)? {
    let matching = lines.filter { $0.range(of: label, options: .regularExpression) != nil }
    guard matching.count == 1, let line = matching.first,
          let range = line.range(of: #"[0-9]+[.,][0-9]+"#, options: .regularExpression),
          let number = Decimal(string: line[range].replacingOccurrences(of: ",", with: ".")),
          number > 0 else { return nil }
    return (number, line)
  }

  @concurrent
  static func preview(_ data: Data) async -> CGImage? {
    guard !Task.isCancelled,
          let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
    else { return nil }
    return thumbnail(source, maxSize: 1200, cacheImmediately: true)
  }

  private static func thumbnail(_ source: CGImageSource, maxSize: Int, cacheImmediately: Bool = false) -> CGImage? {
    CGImageSourceCreateThumbnailAtIndex(source, 0, [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxSize,
      kCGImageSourceShouldCacheImmediately: cacheImmediately
    ] as CFDictionary)
  }
}
