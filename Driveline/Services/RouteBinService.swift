//
//  RouteBinService.swift
//  Driveline
//
//  Created by Damien Glancy on 28/12/2026.
//

import CoreSpotlight
import Foundation
import SwiftData

@MainActor
@Observable
final class RouteBinService {

  private let storage: Task<RouteDeletion, Never>
  private let modelContainer: ModelContainer
  private let spotlight: SpotlightIndexingService

  init(modelContainer: ModelContainer, spotlight: SpotlightIndexingService) {
    self.modelContainer = modelContainer
    self.spotlight = spotlight
    storage = Task.detached { RouteDeletion(modelContainer: modelContainer) }
  }

  func moveToBin(_ ids: [PersistentIdentifier]) async -> Bool {
    let deletion = await storage.value
    let removed = await deletion.moveToBin(ids)
    guard !removed.isEmpty else { return false }
    if !removed.driveIDs.isEmpty { await spotlight.deindexDrives(removed.driveIDs) }
    await scheduleCleanup()
    return true
  }

  func restore(_ ids: [PersistentIdentifier]) async -> Bool {
    let deletion = await storage.value
    let restored = await deletion.restore(ids)
    guard !restored.isEmpty else { return false }
    if !restored.driveIDs.isEmpty {
      let ids = restored.driveIDs
      let context = ModelContext(modelContainer)
      let descriptor = FetchDescriptor<Route>(predicate: #Predicate {
        ids.contains($0.id) && $0.deletedAt == nil
      })
      if let drives = try? context.fetch(descriptor), !drives.isEmpty {
        await spotlight.indexItems(drives.map(SpotlightIndexingService.searchableItem(for:)))
      }
    }
    await scheduleCleanup()
    return true
  }

  func emptyBin() async {
    let deletion = await storage.value
    await deletion.emptyBin()
    await scheduleCleanup()
  }

  func cleanUp() async -> Bool {
    let deletion = await storage.value
    return await deletion.cleanUp(retention: UserPreferences().binRetention)
  }

  func scheduleCleanup() async {
    guard !Driveline.isUITesting() else { return }
    await storage.value.scheduleCleanup(retention: UserPreferences().binRetention)
  }
}
