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

  @Test func restoresMissingDecimalPointsUsingTheSaleAndGradePrices() {
    let values = PumpReading(fragments: [
      .init(text: "Sale £", bounds: CGRect(x: 0, y: 120, width: 40, height: 20)),
      .init(text: "11973", bounds: CGRect(x: 120, y: 100, width: 115, height: 65)),
      .init(text: "Litres", bounds: CGRect(x: 0, y: 50, width: 40, height: 20)),
      .init(text: "6112", bounds: CGRect(x: 120, y: 35, width: 115, height: 60)),
      .init(text: "1759", bounds: CGRect(x: 260, y: 145, width: 50, height: 20)),
      .init(text: "1959", bounds: CGRect(x: 260, y: 115, width: 50, height: 20)),
      .init(text: "2199", bounds: CGRect(x: 260, y: 85, width: 50, height: 20)),
      .init(text: "Minimum delivery 5 litres", bounds: CGRect(x: 100, y: 0, width: 100, height: 10))
    ]).converted(litresPerUnit: 1)
    #expect(abs((values.quantity ?? 0) - 61.12) < 0.0001)
    #expect(values.price == Decimal(string: "1.959"))
  }

  @Test func findsQuantityBelowKronaTotalWhenVisionMissesTheLitreLabel() {
    let values = PumpReading(fragments: [
      .init(text: "60675", bounds: CGRect(x: 45, y: 110, width: 100, height: 35)),
      .init(text: "Kr", bounds: CGRect(x: 157, y: 110, width: 25, height: 25)),
      .init(text: "36,03", bounds: CGRect(x: 75, y: 75, width: 65, height: 25)),
      .init(text: "Kr/L", bounds: CGRect(x: 80, y: 35, width: 30, height: 15)),
      .init(text: "16,84", bounds: CGRect(x: 72, y: 5, width: 50, height: 25))
    ]).converted(litresPerUnit: 1)
    #expect(abs((values.quantity ?? 0) - 36.03) < 0.0001)
    #expect(values.price == Decimal(string: "16.84"))
  }

  @Test func readsGermanPriceInCentsAndChecksMisreadQuantity() {
    let values = PumpReading(fragments: [
      .init(text: "BETRAG", bounds: CGRect(x: 0, y: 100, width: 70, height: 20)),
      .init(text: "165,77", bounds: CGRect(x: 90, y: 90, width: 110, height: 38)),
      .init(text: "LITER", bounds: CGRect(x: 207, y: 55, width: 50, height: 20)),
      .init(text: "5249", bounds: CGRect(x: 90, y: 47, width: 110, height: 38)),
      .init(text: "Preis je Liter", bounds: CGRect(x: 0, y: 10, width: 70, height: 15)),
      .init(text: "3099 Cent", bounds: CGRect(x: 135, y: 8, width: 100, height: 20))
    ]).converted(litresPerUnit: 1)
    #expect(abs((values.quantity ?? 0) - 53.49) < 0.0001)
    #expect(values.price == Decimal(string: "3.099"))
  }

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

    let verified = PumpReading(rows: ["TOTAL 20,00", "VOLUME 10 L", "VOLUME 11 L", "2,00 / L"])
      .converted(litresPerUnit: 1)
    #expect(verified.quantity == 10)
    #expect(verified.price == 2)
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

  @Test func favorsProminentPriceBesideQuantityOverOtherGrades() {
    let values = PumpReading(fragments: [
      .init(text: "VOLUMEN 42,15 L", bounds: CGRect(x: 0.1, y: 0.65, width: 0.22, height: 0.08)),
      .init(text: "1,780 €/L", bounds: CGRect(x: 0.43, y: 0.65, width: 0.18, height: 0.07)),
      .init(text: "1,659 €/L", bounds: CGRect(x: 0.1, y: 0.2, width: 0.12, height: 0.03)),
      .init(text: "1,889 €/L", bounds: CGRect(x: 0.3, y: 0.2, width: 0.12, height: 0.03))
    ]).converted(litresPerUnit: 1)
    #expect(values.quantity == 42.15)
    #expect(values.price == Decimal(string: "1.780"))
  }

  @Test func checksUnlabeledPriceAgainstEuropeanSaleTotal() {
    let values = PumpReading(rows: [
      "IMPORTO € 75,03", "QUANTITÀ 42,15 L", "1,780", "1,659 €/L", "1,889 €/L"
    ]).converted(litresPerUnit: 1)
    #expect(values.quantity == 42.15)
    #expect(values.price == Decimal(string: "1.780"))
  }

  @Test func readsProminentUnlabeledPriceNextToLitres() {
    let values = PumpReading(fragments: [
      .init(text: "42,15 ℓ", bounds: CGRect(x: 0.1, y: 0.65, width: 0.22, height: 0.08)),
      .init(text: "1,780", bounds: CGRect(x: 0.43, y: 0.65, width: 0.18, height: 0.07)),
      .init(text: "1,659 €/L", bounds: CGRect(x: 0.1, y: 0.2, width: 0.12, height: 0.03))
    ]).converted(litresPerUnit: 1)
    #expect(values.quantity == 42.15)
    #expect(values.price == Decimal(string: "1.780"))
  }

  @Test func leavesPriceBlankWhenNearbyGradesAreEquallyProminent() {
    let values = PumpReading(fragments: [
      .init(text: "40,00 L", bounds: CGRect(x: 0.1, y: 0.65, width: 0.15, height: 0.06)),
      .init(text: "1,780 €/L", bounds: CGRect(x: 0.28, y: 0.65, width: 0.15, height: 0.06)),
      .init(text: "1,889 €/L", bounds: CGRect(x: 0.46, y: 0.65, width: 0.15, height: 0.06))
    ]).converted(litresPerUnit: 1)
    #expect(values.quantity == 40)
    #expect(values.price == nil)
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

  @Test func prefersAnExtractedReadingToVisionOCR() async throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { _ in }
    let data = try #require(image.pngData())
    let scan = try await PumpPhotoScanner.scan(data) { _ in
      PumpPhotoIntelligence.Extraction(
        quantity: "10.0", quantityUnit: "gal", unitPrice: "3.80", priceUnit: "gal", saleTotal: "38.00"
      ).reading
    }
    let values = scan.reading.converted(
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

  @Test func scanReadsPumpFixtureAndStripsLocationFromAttachment() async throws {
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
