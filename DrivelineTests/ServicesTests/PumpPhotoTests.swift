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

  @Test func separatesQuantityAndUnitPriceFromTotal() {
    let reading = PumpReading(rows: ["TOTAL € 75,03", "LITRES 42,15", "1,780 €/L"])
    let values = reading.converted(litresPerUnit: 1)
    #expect(values.quantity == 42.15)
    #expect(values.price == Decimal(string: "1.780"))
  }

  @Test func convertsUSGallonsAndKeepsAmbiguousFieldsBlank() {
    let reading = PumpReading(rows: ["10.00 GAL", "PRICE PER UNIT 3.80"])
    let values = reading.converted(litresPerUnit: 1)
    #expect(abs((values.quantity ?? 0) - 37.8541) < 0.0001)
    #expect(abs((values.price ?? 0) * Decimal(string: "3.78541")! - Decimal(string: "3.80")!) < Decimal(string: "0.001")!)

    let partial = PumpReading(rows: ["VOLUME 10 L", "VOLUME 11 L", "2.00 / L"]).converted(litresPerUnit: 1)
    #expect(partial.quantity == nil)
    #expect(partial.price == 2)
  }

  @Test func associatesStandaloneReadingsWithLabelsAboveOrBelow() {
    for rows in [
      ["64.00", "TOTAL", "40.00", "LITRES", "1.60", "/ L"],
      ["TOTAL", "64.00", "LITRES", "40.00", "/ L", "1.60"]
    ] {
      let reading = PumpReading(rows: rows).converted(litresPerUnit: 1)
      #expect(reading.quantity == 40)
      #expect(reading.price == Decimal(string: "1.60"))
    }
  }

  @Test func normalizesExplicitMinorCurrencyPrices() {
    let values = PumpReading(rows: ["137.9 p/L", "35 litres", "TOTAL £ 48.27"]).converted(litresPerUnit: 1)
    #expect(values.quantity == 35)
    #expect(values.price == Decimal(string: "1.379"))
  }

  @Test func scanReadsPumpFixtureAndStripsLocationFromAttachment() async throws {
    let size = CGSize(width: 1200, height: 600)
    let image = UIGraphicsImageRenderer(size: size).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      for (index, line) in ["TOTAL 64.00", "VOLUME 40.00 L", "UNIT PRICE 1.60 / L"].enumerated() {
        (line as NSString).draw(at: CGPoint(x: 60, y: 60 + index * 160), withAttributes: [
          .font: UIFont.monospacedSystemFont(ofSize: 64, weight: .bold),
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

    let scan = try await PumpPhotoScanner.scan(output as Data)
    let values = scan.reading.converted(litresPerUnit: 1)
    #expect(values.quantity == 40)
    #expect(values.price == Decimal(string: "1.60"))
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
