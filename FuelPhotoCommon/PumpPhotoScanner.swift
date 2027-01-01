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
  var suggestedLitres: Decimal?
}

nonisolated enum PumpPhotoScanner {
  typealias Extractor = @Sendable (CGImage, PumpPhotoMetadata) async -> PumpReading?

  @concurrent
  static func scan(
    _ data: Data,
    fuelKind: FuelKind? = nil,
    extract: Extractor? = nil
  ) async throws -> PumpPhotoScan {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] ?? [:]
    let metadata = PumpPhotoMetadata(properties: properties)
    guard let image = thumbnail(source, maxSize: 2400) else { throw CocoaError(.fileReadCorruptFile) }

    try Task.checkCancellation()
    let reading: PumpReading?
    var suggestedLitres: Decimal?
    if fuelKind == .electricity {
      reading = nil
    } else if let extract {
      reading = await extract(image, metadata)
    } else {
      let analysis = analyze(image)
      if let verified = analysis.reading {
        reading = verified
      } else {
        suggestedLitres = quantitySuggestion(from: analysis.observations)
        reading = await modelReading(from: image, metadata: metadata, observations: analysis.observations)
        if reading != nil { suggestedLitres = nil }
      }
    }
    try Task.checkCancellation()

    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
      throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return PumpPhotoScan(image: output as Data, reading: reading, metadata: metadata, suggestedLitres: suggestedLitres)
  }

  static func quantitySuggestion(from observations: [TextObservation]) -> Decimal? {
    guard let display = PumpDisplay(observations),
          let text = display.volume.candidates.first,
          text.range(of: #"^[0-9]{1,3}[.,][0-9]{2}$"#, options: .regularExpression) != nil else { return nil }
    let values = display.volume.values(scale: 100)
    guard values.count == 1, let value = values.first, value <= 100 else { return nil }
    return value
  }

  private static func modelReading(
    from image: CGImage, metadata: PumpPhotoMetadata, observations: [TextObservation]
  ) async -> PumpReading? {
    guard !Task.isCancelled else { return nil }
    let grouped = observations.sorted { $0.bounds.midY > $1.bounds.midY }.map {
      "x=\(Int($0.bounds.midX * 100)), y=\(Int($0.bounds.midY * 100)): \($0.text)"
    }
    guard var result = await PumpPhotoIntelligence.extract(from: image, metadata: metadata, recognizedLines: grouped)
    else { return nil }
    if let display = PumpDisplay(observations) {
      guard display.supports(result) else { return nil }
    }
    result.needsReview = true
    return result
  }

  typealias Analysis = (reading: PumpReading?, observations: [TextObservation])

  static func analyze(_ image: CGImage) -> Analysis {
    let initial = analyzeDisplay(image)
    return refine(initial, in: image)
  }

  static func refine(_ initial: Analysis, in image: CGImage) -> Analysis {
    func roundsToTotal(_ reading: PumpReading?) -> Bool {
      guard let reading, let total = reading.observedTotal else { return false }
      return abs(reading.quantity * reading.unitPrice - total) <= Decimal(5) / 1_000
    }

    guard !Task.isCancelled, !roundsToTotal(initial.reading) else { return initial }
    if let display = PumpDisplay(panelsIn: image, observations: initial.observations),
       let reading = display.reading(image: image), roundsToTotal(reading) {
      return (reading, initial.observations)
    }
    guard initial.observations.contains(where: { ["price per", "pence per litre", "preis je liter"].contains($0.text) })
    else { return initial }

    // Vision can shift the label bounds enough to clip segments from the digit crops.
    let longest = max(image.width, image.height)
    for size in [2_200, 1_600] where size < longest {
      guard !Task.isCancelled else { break }
      let width = image.width * size / longest
      let height = image.height * size / longest
      guard let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      ) else { continue }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      guard let scaled = context.makeImage() else { continue }
      let retry = analyzeDisplay(scaled)
      if roundsToTotal(retry.reading) { return retry }
    }
    return initial
  }

  private static func analyzeDisplay(_ image: CGImage) -> Analysis {
    var observations = recognizeText(in: image)
    let original = observations.compactMap { $0.candidates.first }
    guard !Task.isCancelled else { return (nil, []) }
    if let sale = observations.first(where: { ["sale f", "sale €"].contains($0.text) }),
       let crop = PumpDisplay.crop(sale.bounds.insetBy(dx: -sale.bounds.width * 0.6, dy: -sale.bounds.height * 0.6), from: image),
       let label = recognizeText(in: crop).first(where: { $0.text.hasPrefix("sale") }) {
      observations.append(TextObservation(candidates: label.candidates, bounds: sale.bounds))
    }
    if let reading = PumpDisplay(observations)?.reading(image: image) {
      return (reading, observations)
    }
    if let receipt = heuristicReading(from: original), receipt.observedTotal != nil { return (receipt, observations) }
    let regions = [CGRect(x: 0.2, y: 0.4, width: 0.6, height: 0.6), CGRect(x: 0, y: 2.0 / 3, width: 1, height: 1.0 / 3)]
    for region in regions {
      guard !Task.isCancelled, let crop = PumpDisplay.crop(region, from: image) else { break }
      let extra = recognizeText(in: crop)
      observations += extra.map { observation in
        let box = observation.bounds
        return TextObservation(candidates: observation.candidates, bounds: CGRect(
          x: region.minX + box.minX * region.width, y: region.minY + box.minY * region.height,
          width: box.width * region.width, height: box.height * region.height
        ))
      }
      if let reading = PumpDisplay(observations)?.reading(image: image) {
        return (reading, observations)
      }
    }
    return (nil, observations)
  }

  struct TextObservation {
    let candidates: [String]
    let bounds: CGRect

    var text: String { candidates.first?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "" }
  }

  static func recognizeText(in image: CGImage) -> [TextObservation] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    let handler = VNImageRequestHandler(cgImage: image)
    guard (try? handler.perform([request])) != nil else { return [] }
    return (request.results ?? []).map {
      TextObservation(candidates: $0.topCandidates(4).map(\.string), bounds: $0.boundingBox)
    }
  }

  static func displayReading(
    from observations: [TextObservation], refineTotal: (CGRect) -> [Decimal] = { _ in [] }
  ) -> PumpReading? {
    PumpDisplay(observations)?.reading(refineTotal: refineTotal)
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
