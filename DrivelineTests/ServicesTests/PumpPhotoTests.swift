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

  @Test func suggestedQuantityRequiresReviewAndDoesNotOverwriteManualAmounts() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let scan = PumpPhotoScan(
      image: Data(), reading: nil, metadata: PumpPhotoMetadata(properties: [:]), suggestedLitres: 32.5
    )
    var fields = FuelPhotoFields()
    fields.apply(scan, historical: false, using: presenter)
    #expect(fields.quantity == "32.5")
    #expect(fields.needsReview)
    #expect(fields.inputVolume == .litres)
    #expect(!fields.isValid(using: presenter))
    fields.clearReading(using: presenter)
    #expect(fields.quantity.isEmpty)
    #expect(!fields.needsReview)

    fields.quantity = "31"
    fields.price = "1.5"
    fields.apply(scan, historical: false, using: presenter)
    #expect(fields.quantity == "31")
    #expect(fields.price == "1.5")
    #expect(fields.localTotal(using: presenter) == 46.5)
    #expect(!fields.needsReview)
  }

  @Test func sharedEntryRequiresEitherNoCoordinatesOrACompleteValidPair() throws {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    var fields = FuelPhotoFields()
    fields.quantity = "10.5"
    fields.price = "1.75"
    #expect(fields.isValid(using: presenter))
    let amounts = try #require(fields.amounts(using: presenter))
    #expect(amounts.litres == 10.5)
    #expect(amounts.pricePerLitre == 1.75)
    fields.latitude = "53.35"
    #expect(!fields.isValid(using: presenter))
    fields.longitude = "181"
    #expect(!fields.isValid(using: presenter))
    fields.longitude = "-6.26"
    #expect(fields.isValid(using: presenter))
    #expect(fields.coordinate(using: presenter)?.longitude == -6.26)
    fields.price = "0"
    #expect(!fields.isValid(using: presenter))
    #expect(fields.localTotal(using: presenter) == nil)
  }

  @Test func corruptInboxItemDoesNotBlockValidPhotos() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let inbox = FuelPhotoInbox(directory: directory)
    let entry = FuelPhotoImport(
      id: UUID(), recordedAt: .now, quantityLitres: 40, pricePerLitre: 2,
      currencyCode: "EUR", latitude: nil, longitude: nil, image: Data([1])
    )
    try inbox.enqueue(entry)
    let corrupt = directory.appending(path: "damaged.fuelstop")
    try Data([0]).write(to: corrupt)
    let container = try ModelContainer(for: FuelStop.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let ids = FuelPhotoImporter.drain(inbox, into: container.mainContext)
    let stops = try container.mainContext.fetch(FetchDescriptor<FuelStop>())
    #expect(ids == stops.map(\.persistentModelID))
    #expect(stops.count == 1)
    #expect(stops.first?.photoImportID == entry.id)
    #expect(try inbox.pendingFiles() == [corrupt])
  }

  @Test
  func unscaledCurrencyRequiresMatchingSaleTotal() {
    let reading = PumpReading(
      quantity: 40, unitPrice: 2, quantityUnit: .litres, priceUnit: .litres, currencyCode: "CHF"
    )
    #expect(reading.reconcilingSale(nil, totalHasDecimal: false) == nil)
    #expect(reading.reconcilingSale(8, totalHasDecimal: true) == nil)
    #expect(reading.reconcilingSale(80, totalHasDecimal: true)?.quantity == 40)
  }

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

  @Test func boundsPreviewSizeAndPreservesAspectRatio() async throws {
    let size = CGSize(width: 2400, height: 1600)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { _ in
      UIColor.black.setFill()
      UIRectFill(CGRect(origin: .zero, size: size))
    }

    let result = await PumpPhotoScanner.preview(data)
    let preview = try #require(result)
    #expect(preview.width == 1200)
    #expect(preview.height == 800)
  }

  @Test func rejectsInvalidPreviewData() async {
    #expect(await PumpPhotoScanner.preview(Data([0, 1, 2])) == nil)
  }

  @Test func keepsOriginalPhotoForTheEditorPreview() async throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { _ in
      UIColor.black.setFill()
      UIRectFill(CGRect(x: 0, y: 0, width: 64, height: 64))
    }
    let original = try #require(image.pngData())
    let state = FuelStopPhotoState()

    let scan = state.scan(historical: false, load: { original }, extract: { _, _ in nil }) { result in
      #expect(result.reading == nil)
    }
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
      return await PumpPhotoIntelligence.extract(from: pixels, metadata: PumpPhotoMetadata(properties: [:]))
    }

    #expect(await task.value == nil)
  }

  @Test func electricityKeepsPhotoWithoutAnalyzingIt() async throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { _ in }
    let data = try #require(image.pngData())
    let scan = try await PumpPhotoScanner.scan(data, fuelKind: .electricity) { _, _ in
      Issue.record("Unexpected pump analysis")
      return nil
    }
    #expect(!scan.image.isEmpty)
    #expect(scan.reading == nil)
    #expect(scan.suggestedLitres == nil)
  }

  @Test func usesTheExtractedReading() async throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { _ in }
    let data = try #require(image.pngData())
    let scan = try await PumpPhotoScanner.scan(data) { _, metadata in
      #expect(PumpPhotoIntelligence.locationContext(for: metadata) == nil)
      return PumpPhotoIntelligence.Extraction(
        quantity: "10.0", quantityUnit: "gal", unitPrice: "3.80", priceUnit: "gal", saleTotal: "38.00", priceCurrency: nil
      ).reading
    }
    let values = try #require(scan.reading).decimalAmounts(
      litresPerUnit: PumpReading.Volume.gallons.decimalLitres
    )
    #expect(values.quantity == 10)
    #expect(values.price == Decimal(string: "3.80"))
  }

  @Test(arguments: [
    PumpPhotoIntelligence.Extraction(
      quantity: nil, quantityUnit: "L", unitPrice: "1.60", priceUnit: "L", saleTotal: "64.00", priceCurrency: nil
    ),
    PumpPhotoIntelligence.Extraction(
      quantity: "40.00", quantityUnit: "L", unitPrice: "0", priceUnit: "L", saleTotal: nil, priceCurrency: nil
    )
  ])
  func rejectsIncompleteOrInvalidModelReadings(extraction: PumpPhotoIntelligence.Extraction) {
    #expect(extraction.reading == nil)
  }

  @Test(arguments: [
    ("6.129", "2059", "126.20", "EUR cents"),
    ("6129", "205.9", "126.20", "EUR cents"),
    ("61.29", "2059", "12620", "EUR"),
    ("61.29", "2.059", "126.20", "EUR")
  ])
  func reconcilesEuroPumpDigits(quantity: String, price: String, total: String, currency: String) throws {
    let reading = try #require(PumpPhotoIntelligence.Extraction(
      quantity: quantity, quantityUnit: "L", unitPrice: price, priceUnit: "L",
      saleTotal: total, priceCurrency: currency
    ).reading)
    #expect(reading.quantity == Decimal(string: "61.29"))
    #expect(reading.unitPrice == Decimal(string: "2.059"))
  }

  @Test(arguments: [
    ("56,96", "16,99", "967,75", "SEK", "SEK", "56.96", "16.99"),
    ("5696", "1699", "96775", "SEK", "SEK", "56.96", "16.99"),
    ("4000", "2199", "879,60", "NOK", "NOK", "40", "21.99"),
    ("4000", "1499", "59.96", "GBP pence", "GBP", "40", "1.499"),
    ("40", "1.499", "59.96", "GBP", "GBP", "40", "1.499"),
    ("40", "1.699", "67.96", "CAD", "CAD", "40", "1.699")
  ])
  func appliesForeignPumpReading(
    quantity: String, price: String, total: String, currency: String,
    expectedCode: String, expectedQuantity: String, expectedPrice: String
  ) throws {
    let reading = try #require(PumpPhotoIntelligence.Extraction(
      quantity: quantity, quantityUnit: "L", unitPrice: price, priceUnit: "L",
      saleTotal: total, priceCurrency: currency
    ).reading)
    #expect(reading.quantity == Decimal(string: expectedQuantity))
    #expect(reading.unitPrice == Decimal(string: expectedPrice))

    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    var fields = FuelPhotoFields()
    let scan = PumpPhotoScan(image: Data(), reading: reading, metadata: PumpPhotoMetadata(properties: [:]))
    fields.apply(scan, historical: false, using: presenter)
    #expect(fields.currencyCode == expectedCode)
    #expect(fields.quantity == expectedQuantity)
    #expect(fields.price == expectedPrice)

    var electric = presenter
    electric.fuelKind = .electricity
    fields.price = "0.42"
    fields.clearReading(using: electric)
    #expect(fields.quantity.isEmpty)
    #expect(fields.price == "0.42")
    #expect(fields.currencyCode == nil)
    fields.apply(scan, historical: true, using: electric)
    #expect(fields.reading == nil)
    #expect(fields.inputVolume == nil)
    #expect(fields.price == "0.42")
  }

  @Test func acceptsLargeEuroSaleWhenTheNumbersAgree() throws {
    let reading = try #require(PumpPhotoIntelligence.Extraction(
      quantity: "60", quantityUnit: "L", unitPrice: "3.65", priceUnit: "L",
      saleTotal: "219.00", priceCurrency: "EUR"
    ).reading)
    #expect(reading.quantity == 60)
    #expect(reading.unitPrice == Decimal(string: "3.65"))
  }

  @Test func usesPlausibleEuroPriceWhenTotalIsMissing() throws {
    let reading = try #require(PumpPhotoIntelligence.Extraction(
      quantity: "61.29", quantityUnit: "L", unitPrice: "2059", priceUnit: "L",
      saleTotal: nil, priceCurrency: "EUR cents"
    ).reading)
    #expect(reading.quantity == Decimal(string: "61.29"))
    #expect(reading.unitPrice == Decimal(string: "2.059"))
  }

  @Test func rejectsEuroSaleWhenDecimalShiftsCannotReconcileIt() {
    let extraction = PumpPhotoIntelligence.Extraction(
      quantity: "61.29", quantityUnit: "L", unitPrice: "205.9", priceUnit: "L",
      saleTotal: "95.00", priceCurrency: "EUR cents"
    )
    #expect(extraction.reading == nil)
  }

  @Test func interpretsLabelledVisionObservationsForReview() throws {
    let reading = try #require(PumpPhotoScanner.heuristicReading(from: [
      "Volume 46,25 L", "Price per L 16,99 SEK", "Total 785,79 SEK"
    ]))
    #expect(reading.quantity == Decimal(4_625) / 100)
    #expect(reading.unitPrice == Decimal(1_699) / 100)
    #expect(reading.observedTotal == Decimal(78_579) / 100)
    #expect(reading.currencyCode == "SEK")
    #expect(reading.needsReview == true)
  }

  @Test func extractsImperialGallons() throws {
    let reading = try #require(PumpPhotoIntelligence.Extraction(
      quantity: "10", quantityUnit: "UK gal", unitPrice: "5", priceUnit: "UK gal",
      saleTotal: "50", priceCurrency: "GBP"
    ).reading)
    #expect(reading.quantityUnit == .imperialGallons)
    #expect(reading.matchesSaleTotal(50))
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

    let scan = try await PumpPhotoScanner.scan(output as Data) { _, metadata in
      let context = PumpPhotoIntelligence.locationContext(for: metadata)
      #expect(context?.contains("latitude 53.35, longitude -6.26") == true)
      return nil
    }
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

  @Test(arguments: [false, true])
  func sharedImportCanBeReplayedAndAttachmentPersists(includesEntryFields: Bool) throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let inbox = FuelPhotoInbox(directory: directory.appending(path: "inbox"))
    let entry = FuelPhotoImport(
      id: UUID(), recordedAt: .now, quantityLitres: 40, pricePerLitre: 2,
      currencyCode: "SEK", latitude: 53, longitude: -6, image: Data([1, 2, 3]),
      fuelKindRawValue: includesEntryFields ? FuelKind.e5Petrol.rawValue : nil,
      octaneRawValue: includesEntryFields ? FuelOctane.ron98.rawValue : nil,
      odometerMetres: includesEntryFields ? 123_456 : nil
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
    #expect(stops.first?.currencyCode == "SEK")
    #expect(stops.first?.pumpPhoto == entry.image)
    #expect(stops.first?.longitude == entry.longitude)
    #expect(stops.first?.fuelKind == (includesEntryFields ? .e5Petrol : nil))
    #expect(stops.first?.octane == (includesEntryFields ? .ron98 : nil))
    #expect(stops.first?.odometerMetres == entry.odometerMetres)
  }
}
