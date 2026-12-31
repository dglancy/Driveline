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
  let reading: PumpReading
  let metadata: PumpPhotoMetadata
}

nonisolated enum PumpPhotoScanner {

  @concurrent
  static func scan(_ data: Data) async throws -> PumpPhotoScan {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] ?? [:]
    let metadata = PumpPhotoMetadata(properties: properties)
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 2400
    ] as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }

    try Task.checkCancellation()
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.automaticallyDetectsLanguage = true
    request.usesLanguageCorrection = false
    let recognized: [VNRecognizedTextObservation]
    do {
      try VNImageRequestHandler(cgImage: image).perform([request])
      recognized = request.results ?? []
    } catch {
      recognized = []
    }
    try Task.checkCancellation()
    let fragments: [PumpReading.Fragment] = recognized.compactMap { observation in
      guard let candidate = observation.topCandidates(1).first, candidate.confidence >= 0.4 else { return nil }
      let bounds = observation.boundingBox.applying(
        CGAffineTransform(scaleX: CGFloat(image.width), y: CGFloat(image.height))
      )
      return PumpReading.Fragment(text: candidate.string, bounds: bounds)
    }

    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
      throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return PumpPhotoScan(image: output as Data, reading: PumpReading(fragments: fragments), metadata: metadata)
  }
}
