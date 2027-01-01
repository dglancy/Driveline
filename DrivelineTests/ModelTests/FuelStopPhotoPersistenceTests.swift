//
//  FuelStopPhotoPersistenceTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation
import SwiftData
import Testing
import UIKit
@testable import Driveline

@MainActor
struct FuelStopPhotoPersistenceTests {
  @Test func existingStoreOpensWithOptionalPhotoFields() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "default.store")
    try createLegacyStore(at: url)

    let schema = Schema([Drive.self, Position.self, Weather.self, FuelStop.self])
    let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let stops = try container.mainContext.fetch(FetchDescriptor<FuelStop>())
    let stop = try #require(stops.first)
    #expect(stops.count == 1)
    #expect(stop.quantityLitres == 42)
    #expect(stop.pricePerLitre == 2)
    #expect(stop.countryName == nil)
    #expect(stop.deletedAt == nil)
    #expect(stop.pumpPhoto == nil)
    #expect(stop.photoImportID == nil)
    #expect(stop.octane == nil)
    #expect(stop.exactQuantityLitres == nil)
    #expect(stop.fuelRate == nil)
    #expect(stop.convertedTotal == nil)
  }

  @Test func loadsPersistedPhotoAndPreviewByStopID() async throws {
    let schema = Schema([FuelStop.self])
    let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let withPhoto = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    let withoutPhoto = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    let size = CGSize(width: 48, height: 32)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      UIColor.black.setFill()
      UIRectFill(CGRect(origin: .zero, size: size))
    }
    let data = try #require(image.pngData())
    withPhoto.pumpPhoto = data
    container.mainContext.insert(withPhoto)
    container.mainContext.insert(withoutPhoto)
    try #require(container.mainContext.saveChanges("save photo loader fixtures"))

    let loaded = await FuelStopPhotoLoader.load(id: withPhoto.persistentModelID, container: container)
    #expect(loaded?.data == data)
    #expect(loaded?.preview.width == 48)
    #expect(loaded?.preview.height == 32)
    #expect(await FuelStopPhotoLoader.load(id: withoutPhoto.persistentModelID, container: container) == nil)
  }

  @Test func persistsFuelConversionAlongsideExactLocalAmounts() throws {
    let schema = Schema([FuelStop.self])
    let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "SEK")
    stop.homeCurrencyCode = "EUR"
    stop.placeName = "Stockholm"
    stop.countryName = "Sweden"
    stop.exactQuantityLitres = Decimal(4_625) / 100
    stop.localTotal = Decimal(7_857_875) / 10_000
    stop.fuelRate = FuelRate(base: "SEK", quote: "EUR", rate: Decimal(88) / 1_000, date: "2026-12-29", source: .manual)
    stop.convertedTotal = stop.localTotal.flatMap { total in stop.fuelRate.map { total * $0.rate } }
    container.mainContext.insert(stop)
    try #require(container.mainContext.saveChanges("save conversion test stop"))

    let reader = ModelContext(container)
    let persisted = try #require(reader.fetch(FetchDescriptor<FuelStop>()).first)
    #expect(persisted.fuelRate?.source == .manual)
    #expect(persisted.fuelRate?.date == "2026-12-29")
    #expect(persisted.localTotal == stop.localTotal)
    #expect(persisted.convertedTotal == stop.convertedTotal)
    #expect(persisted.locationName == "Stockholm, Sweden")
    #expect(persisted.modelContext === reader)
  }

  @Test func failedSaveKeepsInboxEntryForRetry() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let inbox = FuelPhotoInbox(directory: directory.appending(path: "inbox"))
    try inbox.enqueue(FuelPhotoImport(
      id: UUID(), recordedAt: .now, quantityLitres: 40, pricePerLitre: 2,
      currencyCode: "EUR", latitude: nil, longitude: nil, image: Data([1, 2, 3])
    ))

    let schema = Schema([FuelStop.self])
    let url = directory.appending(path: "test.store")
    let writable = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [writable])
    let readOnly = ModelConfiguration(schema: schema, url: url, allowsSave: false, cloudKitDatabase: .none)
    let readOnlyContainer = try ModelContainer(for: schema, configurations: [readOnly])

    FuelPhotoImporter.drain(inbox, into: readOnlyContainer.mainContext)
    #expect(try inbox.pendingFiles().count == 1)
    #expect(try container.mainContext.fetchCount(FetchDescriptor<FuelStop>()) == 0)

    FuelPhotoImporter.drain(inbox, into: container.mainContext)
    #expect(try inbox.pendingFiles().isEmpty)
    #expect(try container.mainContext.fetchCount(FetchDescriptor<FuelStop>()) == 1)
  }

  private func createLegacyStore(at url: URL) throws {
    let schema = Schema([Drive.self, Position.self, Weather.self, Legacy.FuelStop.self])
    let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    container.mainContext.insert(Legacy.FuelStop())
    try #require(container.mainContext.saveChanges("write fuel stops before photo support"))
  }
}

private enum Legacy {
  @Model
  final class FuelStop {
    var recordedAt: Date = Date()
    var fuelKindRawValue: String?
    var quantityLitres: Double = 42
    var pricePerLitre: Decimal = 2
    var currencyCode: String = ""
    var odometerMetres: Double?
    var odometerRequestedAt: Date?
    var odometerAdapterID: UUID?
    var driveID: UUID?
    var placeName: String?
    var latitude: Double?
    var longitude: Double?
    var temperatureCelsius: Double?
    var weatherCondition: String?
    var metadataRequestID: UUID?

    init() {}
  }
}
