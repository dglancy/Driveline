//
//  DriveDeletion.swift
//  Driveline
//
//  Created by Damien Glancy on 28/12/2026.
//

import BackgroundTasks
import Foundation
import SwiftData

@ModelActor
actor DriveDeletion {

  nonisolated static let taskIdentifier = "com.targatrips.Driveline.bin-cleanup"

  func moveToBin(_ ids: [PersistentIdentifier], now: Date = .now) -> [UUID] {
    let drives = matchingDrives(ids, inBin: false).filter { $0.status == .finished }
    drives.forEach { $0.deletedAt = now }
    guard save("move drives to Bin") else { return [] }
    return drives.map(\.id)
  }

  func restore(_ ids: [PersistentIdentifier]) -> [UUID] {
    let drives = matchingDrives(ids, inBin: true)
    drives.forEach { $0.deletedAt = nil }
    guard save("restore drives from Bin") else { return [] }
    return drives.map(\.id)
  }

  func emptyBin() {
    guard let drives = try? modelContext.fetch(Self.binDescriptor) else { return }
    drives.forEach { modelContext.delete($0) }
    _ = save("empty Bin")
  }

  func cleanUp(retention: UserPreferences.BinRetention, now: Date = .now) -> Bool {
    guard let interval = retention.interval else { return true }
    let cutoff = now.addingTimeInterval(-interval)
    do {
      let drives = try modelContext.fetch(Self.binDescriptor)
      guard !Task.isCancelled else { return false }
      for drive in drives where drive.deletedAt.map({ $0 <= cutoff }) == true {
        modelContext.delete(drive)
      }
      return save("remove expired drives from Bin")
    } catch {
      Log.data.error("Failed to fetch drives for Bin cleanup: \(error.localizedDescription)")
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
    do {
      guard let date = try modelContext.fetch(descriptor).first?.deletedAt else {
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

  private static var binDescriptor: FetchDescriptor<Drive> {
    FetchDescriptor(predicate: #Predicate { $0.deletedAt != nil }, sortBy: [SortDescriptor(\.deletedAt)])
  }

  private func matchingDrives(_ ids: [PersistentIdentifier], inBin: Bool) -> [Drive] {
    let descriptor = FetchDescriptor<Drive>(predicate: #Predicate {
      ids.contains($0.persistentModelID) && ($0.deletedAt != nil) == inBin
    })
    return (try? modelContext.fetch(descriptor)) ?? []
  }

  private func save(_ operation: String) -> Bool {
    guard modelContext.saveChanges(operation) else {
      modelContext.rollback()
      return false
    }
    return true
  }
}
