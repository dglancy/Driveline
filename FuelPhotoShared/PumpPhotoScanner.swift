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
    let lines = recognizedLines(in: image)
    guard !Task.isCancelled else { return nil }
    return await PumpPhotoIntelligence.extract(from: image, metadata: metadata, recognizedLines: lines)
      ?? heuristicReading(from: lines)
  }

  private static func recognizedLines(in image: CGImage) -> [String] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    let handler = VNImageRequestHandler(cgImage: image)
    guard (try? handler.perform([request])) != nil else { return [] }
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
  }

  static func heuristicReading(from recognizedLines: [String]) -> PumpReading? {
    let lines = recognizedLines.map { $0.lowercased() }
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
    return PumpReading(
      quantity: quantity.value, unitPrice: price.value, quantityUnit: unit, priceUnit: unit,
      currencyCode: code, observedTotal: total, source: "vision", needsReview: true
    )
  }

  private static func labelledValue(in lines: [String], label: String) -> (value: Decimal, line: String)? {
    let matching = lines.filter { $0.range(of: label, options: .regularExpression) != nil }
    guard matching.count == 1, let line = matching.first,
          let range = line.range(of: #"[0-9]+[.,][0-9]+"#, options: .regularExpression),
          let number = Decimal(string: line[range].replacingOccurrences(of: ",", with: ".")),
          number > 0 else { return nil }
    return (number, line)
  }

  private static func thumbnail(_ source: CGImageSource, maxSize: Int) -> CGImage? {
    CGImageSourceCreateThumbnailAtIndex(source, 0, [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxSize
    ] as CFDictionary)
  }
}
