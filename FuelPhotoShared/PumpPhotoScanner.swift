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

nonisolated struct PumpPhotoScan: Sendable {
  let image: Data
  let reading: PumpReading?
  let metadata: PumpPhotoMetadata
}

nonisolated enum PumpPhotoScanner {
  @concurrent
  static func scan(
    _ data: Data,
    extract: @Sendable (CGImage, PumpPhotoMetadata) async -> PumpReading? = PumpPhotoIntelligence.extract(from:metadata:)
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

  private static func thumbnail(_ source: CGImageSource, maxSize: Int) -> CGImage? {
    CGImageSourceCreateThumbnailAtIndex(source, 0, [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxSize
    ] as CFDictionary)
  }
}
