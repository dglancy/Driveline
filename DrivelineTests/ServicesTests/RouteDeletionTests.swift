//
//  RouteDeletionTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 11/06/2026.
//

@testable import Driveline
internal import CoreSpotlight
import Foundation
import SwiftData
import Testing

@MainActor
final class RouteDeletionTests: SwiftDataBaseTestCase {

  @Test
  func movingAndRestoringPreservesDriveAndRoute() async throws {
    let drive = insertDrive()
    let position = makePosition()
    drive.positions = [position]
    #expect(context!.saveChanges())
    let storage = RouteDeletion(modelContainer: container!)
    let id = drive.persistentModelID
    let now = Date.now

    #expect(await storage.moveToBin([id], now: now).driveIDs == [drive.id])
    #expect(try reload(drive).deletedAt == now)
    #expect(await storage.moveToBin([id], now: now.addingTimeInterval(60)).isEmpty)
    #expect(try reload(drive).deletedAt == now)

    #expect(await storage.restore([id]).driveIDs == [drive.id])
    let restored = try reload(drive)
    #expect(restored.persistentModelID == id)
    #expect(restored.deletedAt == nil)
    #expect(restored.name == "Test Drive")
    #expect(restored.positions?.count == 1)
  }

  @Test
  func movingAndRestoringUpdatesSpotlight() async throws {
    let mock = MockSpotlightIndex()
    let bin = RouteBinService(modelContainer: container!, spotlight: SpotlightIndexingService(index: mock))
    let drive = insertDrive()
    let secondDrive = insertDrive(deletedAt: .now)
    let unselectedDrive = insertDrive(deletedAt: .now)
    #expect(context!.saveChanges())
    let id = drive.persistentModelID

    #expect(await bin.moveToBin([id]))
    #expect(mock.deletedIdentifiers == [drive.id.uuidString])
    #expect(await bin.restore([id, secondDrive.persistentModelID]))
    #expect(Set(mock.indexedItems.map(\.uniqueIdentifier)) == [drive.id.uuidString, secondDrive.id.uuidString])
    #expect(try reload(drive).deletedAt == nil)
    #expect(try reload(secondDrive).deletedAt == nil)
    #expect(try reload(unselectedDrive).deletedAt != nil)
  }

  @Test
  func mixedSelectionRestoresFuelDataAndDrive() async throws {
    let drive = insertDrive()
    let stop = insertStop()
    let photo = Data([1, 2, 3])
    stop.pumpPhoto = photo
    stop.quantityLitres = 42
    try #require(context!.saveChanges())
    let ids = [drive.persistentModelID, stop.persistentModelID]
    let bin = RouteBinService(modelContainer: container!, spotlight: SpotlightIndexingService(index: MockSpotlightIndex()))
    let activeStops = FetchDescriptor<FuelStop>(predicate: #Predicate { $0.deletedAt == nil })

    #expect(await bin.moveToBin(ids))
    let binnedContext = ModelContext(container!)
    #expect(try binnedContext.fetch(activeStops).isEmpty)
    #expect(try reload(drive).deletedAt != nil)

    #expect(await bin.restore(ids))
    let restoredContext = ModelContext(container!)
    let restored = try #require(restoredContext.fetch(activeStops).first)
    #expect(restored.persistentModelID == stop.persistentModelID)
    #expect(restored.pumpPhoto == photo)
    #expect(restored.quantityLitres == 42)
    #expect(try reload(drive).deletedAt == nil)
  }

  @Test
  func changingOneTypeLeavesTheOtherTypeAlone() async throws {
    let drive = insertDrive()
    let stop = insertStop()
    try #require(context!.saveChanges())
    let storage = RouteDeletion(modelContainer: container!)
    let driveID = drive.persistentModelID
    let stopID = stop.persistentModelID

    let fuelMove = await storage.moveToBin([stopID])
    #expect(fuelMove.fuelStopCount == 1)
    #expect(fuelMove.driveIDs.isEmpty)
    #expect(try reload(drive).deletedAt == nil)

    let driveMove = await storage.moveToBin([driveID])
    #expect(driveMove.driveIDs == [drive.id])
    #expect(driveMove.fuelStopCount == 0)

    let driveRestore = await storage.restore([driveID])
    #expect(driveRestore.driveIDs == [drive.id])
    #expect(driveRestore.fuelStopCount == 0)
    let reader = ModelContext(container!)
    #expect(try reader.fetch(FetchDescriptor<FuelStop>()).first?.deletedAt != nil)
  }

  @Test(arguments: [
    UserPreferences.BinRetention.oneDay, .sevenDays, .thirtyDays
  ])
  func cleanupPurgesOnlyDrivesAtOrBeyondCutoff(retention: UserPreferences.BinRetention) async throws {
    let now = Date(timeIntervalSince1970: 3_000_000)
    let interval = try #require(retention.interval)
    let cutoff = now.addingTimeInterval(-interval)
    let expired = insertDrive(deletedAt: cutoff)
    let recent = insertDrive(deletedAt: cutoff.addingTimeInterval(1))
    let active = insertDrive()
    let expiredID = expired.id
    insertStop(deletedAt: cutoff)
    insertStop(deletedAt: cutoff.addingTimeInterval(1))
    insertStop()
    #expect(context!.saveChanges())

    let storage = RouteDeletion(modelContainer: container!)
    #expect(await storage.cleanUp(retention: retention, now: now))
    let persisted = ModelContext(container!)
    #expect(try persisted.fetchCount(FetchDescriptor<Drive>(predicate: #Predicate { $0.id == expiredID })) == 0)
    let stops = try persisted.fetch(FetchDescriptor<FuelStop>())
    #expect(stops.count == 2)
    #expect(stops.contains { $0.deletedAt == cutoff.addingTimeInterval(1) })
    #expect(stops.contains { $0.deletedAt == nil })
    #expect(try reload(recent).deletedAt != nil)
    #expect(try reload(active).deletedAt == nil)
    #expect(await storage.cleanUp(retention: retention, now: now))
  }

  @Test
  func neverRetainsDrivesAndEmptyBinCascades() async throws {
    let drive = insertDrive(deletedAt: .distantPast)
    drive.positions = [makePosition()]
    insertStop(deletedAt: .distantPast)
    insertStop()
    let active = insertDrive()
    #expect(context!.saveChanges())
    let storage = RouteDeletion(modelContainer: container!)

    #expect(await storage.cleanUp(retention: .never))
    #expect(try reload(drive).deletedAt == .distantPast)
    await storage.emptyBin()
    let persisted = ModelContext(container!)
    #expect(try persisted.fetchCount(FetchDescriptor<Drive>()) == 1)
    #expect(try persisted.fetchCount(FetchDescriptor<Position>()) == 0)
    let stops = try persisted.fetch(FetchDescriptor<FuelStop>())
    #expect(stops.count == 1)
    #expect(stops.first?.deletedAt == nil)
    #expect(try reload(active).deletedAt == nil)
  }

  @discardableResult
  private func insertStop(deletedAt: Date? = nil) -> FuelStop {
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    stop.deletedAt = deletedAt
    context!.insert(stop)
    return stop
  }

  private func insertDrive(deletedAt: Date? = nil) -> Drive {
    let drive = Drive(name: "Test Drive", trigger: .manual)
    drive.status = .finished
    drive.endedAt = .now
    drive.deletedAt = deletedAt
    context!.insert(drive)
    return drive
  }

  private func makePosition() -> Position {
    Position(latitude: 53, longitude: -6, altitude: 0, horizontalAccuracy: 1,
             verticalAccuracy: 1, course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 1)
  }
}
