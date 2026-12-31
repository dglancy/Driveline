//
//  PumpPhotoTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation
import ImageIO
import SwiftData
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Driveline

@MainActor
struct PumpPhotoTests {

  @Test(arguments: [
    CGSize(width: 400, height: 300),
    CGSize(width: 300, height: 400)
  ])
  func fitsPumpPhotoAndAllowsZoom(imageSize: CGSize) throws {
    let image = UIGraphicsImageRenderer(size: imageSize).image { _ in
      UIColor.black.setFill()
      UIRectFill(CGRect(origin: .zero, size: imageSize))
    }
    let scrollView = FuelPumpPhotoZoomView.PhotoScrollView()
    scrollView.frame = CGRect(x: 0, y: 0, width: 300, height: 600)
    scrollView.setPhoto(try #require(image.pngData()))
    scrollView.layoutIfNeeded()

    let photo = try #require(scrollView.viewForZooming(in: scrollView))
    let imageView = try #require(photo.subviews.first)
    let expectedRotation = imageSize.width > imageSize.height ? CGFloat.pi / 2 : 0
    #expect(imageView.transform == CGAffineTransform(rotationAngle: expectedRotation))
    #expect(abs(photo.frame.width - 300) < 0.01)
    #expect(abs(photo.frame.height - 400) < 0.01)
    #expect(abs(photo.center.y - 300) < 0.01)

    scrollView.setZoomScale(scrollView.minimumZoomScale * 2, animated: false)
    #expect(abs(photo.frame.width - 600) < 0.01)
    #expect(abs(photo.frame.height - 800) < 0.01)
  }

  @Test func keepsOriginalPhotoForTheEditorPreview() async throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { _ in
      UIColor.black.setFill()
      UIRectFill(CGRect(x: 0, y: 0, width: 64, height: 64))
    }
    let original = try #require(image.pngData())
    let state = FuelStopPhotoState()

    let scan = state.scan(historical: false, load: { original }, apply: { _ in })
    #expect(state.isScanning)
    await scan.value

    #expect(!state.isScanning)
    #expect(!state.hasError)
    #expect(state.originalPhoto == original)
    #expect(try #require(state.image) != original)
  }

  @Test func cancelledExtractionReturnsNoReading() async throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { _ in }
    let pixels = try #require(image.cgImage)
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return await PumpPhotoIntelligence.extract(from: pixels)
    }

    #expect(await task.value == nil)
  }

  @Test func usesTheExtractedReading() async throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { _ in }
    let data = try #require(image.pngData())
    let scan = try await PumpPhotoScanner.scan(data) { _ in
      PumpPhotoIntelligence.Extraction(
        quantity: "10.0", quantityUnit: "gal", unitPrice: "3.80", priceUnit: "gal", saleTotal: "38.00"
      ).reading
    }
    let values = try #require(scan.reading).converted(
      litresPerUnit: Measurement(value: 1, unit: UnitVolume.gallons).converted(to: .liters).value
    )
    #expect(values.quantity == 10)
    #expect(values.price == Decimal(string: "3.80"))
  }

  @Test(arguments: [
    PumpPhotoIntelligence.Extraction(
      quantity: nil, quantityUnit: "L", unitPrice: "1.60", priceUnit: "L", saleTotal: "64.00"
    ),
    PumpPhotoIntelligence.Extraction(
      quantity: "40.00", quantityUnit: "L", unitPrice: "1.60", priceUnit: "L", saleTotal: "80.00"
    ),
    PumpPhotoIntelligence.Extraction(
      quantity: "40.00", quantityUnit: "L", unitPrice: "0", priceUnit: "L", saleTotal: nil
    )
  ])
  func rejectsIncompleteOrInconsistentModelReadings(extraction: PumpPhotoIntelligence.Extraction) {
    #expect(extraction.reading == nil)
  }

  @Test func keepsAttachmentAndMetadataWithoutAnExtractedReading() async throws {
    let size = CGSize(width: 1200, height: 600)
    let image = UIGraphicsImageRenderer(size: size).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      for (index, line) in ["IMPORTO 64,00", "QUANTITÀ 40,00 L", "1,600 €/L", "1,719 €/L    1,899 €/L"].enumerated() {
        (line as NSString).draw(at: CGPoint(x: 60, y: 25 + index * 140), withAttributes: [
          .font: UIFont.monospacedSystemFont(ofSize: index == 3 ? 32 : 64, weight: .bold),
          .foregroundColor: UIColor.black
        ])
      }
    }
    let output = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil))
    let cgImage = try #require(image.cgImage)
    CGImageDestinationAddImage(destination, cgImage, [
      kCGImagePropertyExifDictionary: [
        kCGImagePropertyExifDateTimeOriginal: "2026:12:31 18:30:00",
        kCGImagePropertyExifOffsetTimeOriginal: "+01:00"
      ],
      kCGImagePropertyGPSDictionary: [
        kCGImagePropertyGPSLatitude: 53.35,
        kCGImagePropertyGPSLatitudeRef: "N",
        kCGImagePropertyGPSLongitude: 6.26,
        kCGImagePropertyGPSLongitudeRef: "W"
      ]
    ] as CFDictionary)
    try #require(CGImageDestinationFinalize(destination))

    let scan = try await PumpPhotoScanner.scan(output as Data, extract: { _ in nil })
    #expect(scan.reading == nil)
    var fields = FuelPhotoFields()
    fields.quantity = "35"
    fields.price = "2"
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    fields.apply(scan, historical: true, using: presenter)
    #expect(fields.quantity == "35")
    #expect(fields.price == "2")
    #expect(fields.recordedAt == scan.metadata.recordedAt)
    #expect(scan.metadata.recordedAt == ISO8601DateFormatter().date(from: "2026-12-31T17:30:00Z"))
    #expect(scan.metadata.latitude == 53.35)
    #expect(scan.metadata.longitude == -6.26)

    let attachment = try #require(CGImageSourceCreateWithData(scan.image as CFData, nil))
    let properties = CGImageSourceCopyPropertiesAtIndex(attachment, 0, nil) as? [String: Any] ?? [:]
    let metadata = PumpPhotoMetadata(properties: properties)
    #expect(metadata.latitude == nil)
    #expect(metadata.longitude == nil)
    #expect(metadata.recordedAt == nil)
  }

  @Test func sharedImportCanBeReplayedAndAttachmentPersists() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let inbox = FuelPhotoInbox(directory: directory.appending(path: "inbox"))
    let entry = FuelPhotoImport(
      id: UUID(), recordedAt: .now, quantityLitres: 40, pricePerLitre: 2,
      currencyCode: "EUR", latitude: 53, longitude: -6, image: Data([1, 2, 3])
    )
    try inbox.enqueue(entry)

    let schema = Schema([FuelStop.self])
    let configuration = ModelConfiguration(schema: schema, url: directory.appending(path: "test.store"), cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    FuelPhotoImporter.drain(inbox, into: container.mainContext)
    #expect(try inbox.pendingFiles().isEmpty)

    try inbox.enqueue(entry)
    FuelPhotoImporter.drain(inbox, into: container.mainContext)
    #expect(try inbox.pendingFiles().isEmpty)
    let freshContext = ModelContext(container)
    let stops = try freshContext.fetch(FetchDescriptor<FuelStop>())
    #expect(stops.count == 1)
    #expect(stops.first?.pumpPhoto == entry.image)
    #expect(stops.first?.longitude == entry.longitude)
  }
}
