//
//  PumpPhotoScanner.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

nonisolated struct PumpPhotoScan: Sendable {
  let image: Data
  let reading: PumpReading
  let metadata: PumpPhotoMetadata
}

nonisolated enum PumpPhotoScanner {

  @concurrent
  static func scan(
    _ data: Data,
    extract: @Sendable (CGImage) async -> PumpReading? = PumpPhotoIntelligence.extract(from:)
  ) async throws -> PumpPhotoScan {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] ?? [:]
    let metadata = PumpPhotoMetadata(properties: properties)
    guard let image = thumbnail(source, maxSize: 2400) else { throw CocoaError(.fileReadCorruptFile) }

    try Task.checkCancellation()
    let extracted = await extract(image)
    try Task.checkCancellation()
    let reading: PumpReading
    if let extracted {
      reading = extracted
    } else {
      let fragments = recognize(CIImage(cgImage: image))
      let initial = PumpReading(fragments: fragments)
      reading = try retryReading(initial, source: source)
    }

    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
      throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return PumpPhotoScan(image: output as Data, reading: reading, metadata: metadata)
  }

  private static func thumbnail(_ source: CGImageSource, maxSize: Int) -> CGImage? {
    CGImageSourceCreateThumbnailAtIndex(source, 0, [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxSize
    ] as CFDictionary)
  }

  private static func retryReading(
    _ initial: PumpReading, source: CGImageSource
  ) throws -> PumpReading {
    guard !initial.matchesSaleTotal, let larger = thumbnail(source, maxSize: 4200) else { return initial }
    try Task.checkCancellation()
    let image = CIImage(cgImage: larger)
    let detailed = PumpReading(fragments: recognize(image))
    try Task.checkCancellation()
    if detailed.matchesSaleTotal { return detailed }
    let inverted = image.applyingFilter("CIColorInvert")
    let alternate = PumpReading(fragments: recognize(inverted))
    try Task.checkCancellation()
    if alternate.matchesSaleTotal { return alternate }
    let initialValues = initial.converted(litresPerUnit: 1)
    let alternateValues = alternate.converted(litresPerUnit: 1)
    if initialValues.quantity == nil || initialValues.price == nil,
       alternateValues.quantity != nil, alternateValues.price != nil { return alternate }
    return initial
  }

  private static func recognize(_ image: CIImage) -> [PumpReading.Fragment] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.automaticallyDetectsLanguage = true
    request.usesLanguageCorrection = false
    do {
      try VNImageRequestHandler(ciImage: image).perform([request])
    } catch {
      return []
    }
    return (request.results ?? []).compactMap { observation in
      guard let candidate = observation.topCandidates(1).first, candidate.confidence >= 0.4 else { return nil }
      let bounds = observation.boundingBox.applying(
        CGAffineTransform(scaleX: image.extent.width, y: image.extent.height)
      )
      return PumpReading.Fragment(text: candidate.string, bounds: bounds)
    }
  }
}
