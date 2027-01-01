//
//  RouteDeletion.swift
//  Driveline
//
//  Created by Damien Glancy on 28/12/2026.
//

import BackgroundTasks
import Foundation
import SwiftData

@ModelActor
actor RouteDeletion {

  nonisolated static let taskIdentifier = "com.targatrips.Driveline.bin-cleanup"

  struct Changes: Sendable {
    let driveIDs: [UUID]
    let fuelStopCount: Int

    var isEmpty: Bool { driveIDs.isEmpty && fuelStopCount == 0 }
  }

  func moveToBin(_ ids: [PersistentIdentifier], now: Date = .now) -> Changes {
    updateBin(ids, inBin: false, deletedAt: now)
  }

  func restore(_ ids: [PersistentIdentifier]) -> Changes {
    updateBin(ids, inBin: true, deletedAt: nil)
  }

  private func updateBin(_ ids: [PersistentIdentifier], inBin: Bool, deletedAt: Date?) -> Changes {
    let empty = Changes(driveIDs: [], fuelStopCount: 0)
    guard !ids.isEmpty else { return empty }
    do {
      // A store can reuse the same row number for different entities.
      let driveIDs = ids.filter { $0.entityName == Schema.entityName(for: Route.self) }
      let fuelIDs = ids.filter { $0.entityName == Schema.entityName(for: FuelStop.self) }
      let drives = try matchingDrives(driveIDs, inBin: inBin).filter { inBin || $0.status == .finished }
      let stops = try matchingFuelStops(fuelIDs, inBin: inBin)
      drives.forEach { $0.deletedAt = deletedAt }
      stops.forEach { $0.deletedAt = deletedAt }
      guard save(inBin ? "restore items from Bin" : "move items to Bin") else { return empty }
      return Changes(driveIDs: drives.map(\.id), fuelStopCount: stops.count)
    } catch {
      Log.data.error("Failed to fetch items for Bin update: \(error.localizedDescription)")
      return empty
    }
  }

  func emptyBin() {
    do {
      let drives = try modelContext.fetch(Self.binDescriptor)
      let stops = try modelContext.fetch(Self.fuelBinDescriptor)
      drives.forEach { modelContext.delete($0) }
      stops.forEach { modelContext.delete($0) }
      _ = save("empty Bin")
    } catch {
      Log.data.error("Failed to fetch items to empty Bin: \(error.localizedDescription)")
    }
  }

  func cleanUp(retention: UserPreferences.BinRetention, now: Date = .now) -> Bool {
    guard let interval = retention.interval else { return true }
    let cutoff = now.addingTimeInterval(-interval)
    do {
      let drives = try modelContext.fetch(Self.binDescriptor)
      let stops = try modelContext.fetch(Self.fuelBinDescriptor)
      guard !Task.isCancelled else { return false }
      for drive in drives where drive.deletedAt.map({ $0 <= cutoff }) == true {
        modelContext.delete(drive)
      }
      for stop in stops where stop.deletedAt.map({ $0 <= cutoff }) == true {
        modelContext.delete(stop)
      }
      return save("remove expired items from Bin")
    } catch {
      Log.data.error("Failed to fetch items for Bin cleanup: \(error.localizedDescription)")
      return false
    }
  }

  func scheduleCleanup(retention: UserPreferences.BinRetention) {
    let scheduler = BGTaskScheduler.shared
    guard let interval = retention.interval else {
      scheduler.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
      return
    }

    var descriptor = Self.binDescriptor
    descriptor.fetchLimit = 1
    var fuelDescriptor = Self.fuelBinDescriptor
    fuelDescriptor.fetchLimit = 1
    do {
      let driveDate = try modelContext.fetch(descriptor).first?.deletedAt
      let fuelDate = try modelContext.fetch(fuelDescriptor).first?.deletedAt
      guard let date = [driveDate, fuelDate].compactMap({ $0 }).min() else {
        scheduler.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
        return
      }
      let request = BGProcessingTaskRequest(identifier: Self.taskIdentifier)
      request.earliestBeginDate = max(date.addingTimeInterval(interval), .now)
      scheduler.submitTaskRequest(request) { error in
        if let error {
          Log.lifecycle.error("Failed to schedule Bin cleanup: \(error.localizedDescription)")
        }
      }
    } catch {
      Log.data.error("Failed to fetch the next Bin cleanup date: \(error.localizedDescription)")
    }
  }

  private static var binDescriptor: FetchDescriptor<Route> {
    FetchDescriptor(predicate: #Predicate { $0.deletedAt != nil }, sortBy: [SortDescriptor(\.deletedAt)])
  }

  private static var fuelBinDescriptor: FetchDescriptor<FuelStop> {
    FetchDescriptor(predicate: #Predicate { $0.deletedAt != nil }, sortBy: [SortDescriptor(\.deletedAt)])
  }

  private func matchingDrives(_ ids: [PersistentIdentifier], inBin: Bool) throws -> [Route] {
    guard !ids.isEmpty else { return [] }
    let descriptor = FetchDescriptor<Route>(predicate: #Predicate {
      ids.contains($0.persistentModelID) && ($0.deletedAt != nil) == inBin
    })
    return try modelContext.fetch(descriptor)
  }

  private func matchingFuelStops(_ ids: [PersistentIdentifier], inBin: Bool) throws -> [FuelStop] {
    guard !ids.isEmpty else { return [] }
    let descriptor = FetchDescriptor<FuelStop>(predicate: #Predicate {
      ids.contains($0.persistentModelID) && ($0.deletedAt != nil) == inBin
    })
    return try modelContext.fetch(descriptor)
  }

  private func save(_ operation: String) -> Bool {
    guard modelContext.saveChanges(operation) else {
      modelContext.rollback()
      return false
    }
    return true
  }
}
