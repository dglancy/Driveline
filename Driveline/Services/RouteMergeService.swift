//
//  RouteMergeService.swift
//  Driveline
//
//  Created by Damien Glancy on 17/06/2026.
//

import Foundation
import SwiftData

// MARK: - RouteMergeResult

struct RouteMergeResult: Sendable {

  // MARK: - Properties

  let mergedID: PersistentIdentifier
  let deletedIDs: [UUID]
}

// MARK: - RouteMergeService

@ModelActor
actor RouteMergeService {

  // MARK: - Actions

  /// Merges two drives into a new combined drive in a background context, reporting progress
  /// as positions are re-parented. Spotlight (de)indexing is left to the caller via the
  /// returned identifiers, since the indexing service is `@MainActor`.
  func merge(
    driveIDs: [PersistentIdentifier],
    mergedName: String?,
    onProgress: @Sendable (Double) -> Void
  ) async -> RouteMergeResult? {
    let uniqueIDs = Array(Set(driveIDs))
    guard uniqueIDs.count >= 2 else { return nil }
    let descriptor = FetchDescriptor<Route>(predicate: #Predicate {
      uniqueIDs.contains($0.persistentModelID) && $0.deletedAt == nil
    })
    let drives = ((try? modelContext.fetch(descriptor)) ?? [])
      .sorted { $0.startedAt < $1.startedAt }
    guard drives.count == uniqueIDs.count,
          let first = drives.first,
          let last = drives.last,
          drives.allSatisfy({ $0.isWalk == first.isWalk }) else { return nil }
    let arrival = drives.reversed().max {
      ($0.endedAt ?? .distantPast) < ($1.endedAt ?? .distantPast)
    } ?? last

    let combinedPositions = drives
      .flatMap { positions(forDriveID: $0.id) }
      .sorted { $0.timestamp < $1.timestamp }

    let merged = Route(name: mergedName)
    merged.startedAt = first.startedAt
    merged.endedAt = arrival.endedAt
    merged.trigger = drives.contains { $0.trigger == .automatic } ? .automatic : .manual
    merged.status = .finished
    if first.isWalk { merged.category = .walk }
    merged.startPlaceName = first.startPlaceName
    merged.endPlaceName = arrival.endPlaceName
    merged.startOdometerMetres = first.startOdometerMetres
    merged.endOdometerMetres = arrival.endOdometerMetres
    merged.endOdometerIsEstimated = arrival.endOdometerIsEstimated
    merged.weatherReadings = [first.startWeather, arrival.endWeather].compactMap { $0 }
    modelContext.insert(merged)

    await reparent(positions: combinedPositions, to: merged, onProgress: onProgress)

    merged.accumulatedDistanceMetres = Route.distanceMetres(for: combinedPositions)
    merged.storeEndOdometerEstimateIfNeeded()

    let currentContext = ModelContext(modelContainer)
    guard (try? currentContext.fetchCount(descriptor)) == uniqueIDs.count else {
      modelContext.rollback()
      return nil
    }
    let deletedIDs = drives.map(\.id)
    drives.forEach { modelContext.delete($0) }
    guard modelContext.saveChanges("drive merge") else { return nil }

    return RouteMergeResult(mergedID: merged.persistentModelID, deletedIDs: deletedIDs)
  }

  func mergeDay(
    containing date: Date,
    calendar: Calendar = .current,
    isWalk: Bool = false,
    onProgress: @Sendable (Double) -> Void = { _ in }
  ) async -> RouteMergeResult? {
    let interval = calendar.dateInterval(of: .day, for: date)
    guard let interval else { return nil }
    let descriptor = FetchDescriptor<Route>(
      predicate: #Predicate { $0.deletedAt == nil && $0.startedAt >= interval.start && $0.startedAt < interval.end },
      sortBy: [SortDescriptor(\.startedAt, order: .forward)]
    )
    guard let candidates = try? modelContext.fetch(descriptor) else { return nil }
    let eligible = candidates.filter {
      $0.isWalk == isWalk && $0.status == .finished && $0.endedAt.map(interval.contains) == true
    }
    guard eligible.count >= 2 else { return nil }
    return await merge(
      driveIDs: eligible.map(\.persistentModelID),
      mergedName: nil,
      onProgress: onProgress
    )
  }

  // MARK: - Private

  private func reparent(
    positions: [Position],
    to merged: Route,
    onProgress: @Sendable (Double) -> Void
  ) async {
    let total = positions.count
    if total == 0 {
      onProgress(1)
    } else {
      let batchSize = Constants.Configuration.driveMergeProgressBatchSize
      for (index, position) in positions.enumerated() {
        position.drive = merged
        if (index + 1) % batchSize == 0 || index == total - 1 {
          onProgress(Double(index + 1) / Double(total))
          await Task.yield()
        }
      }
    }
  }

  private func positions(forDriveID driveID: UUID) -> [Position] {
    let descriptor = FetchDescriptor<Position>(
      predicate: #Predicate { $0.drive?.id == driveID },
      sortBy: [SortDescriptor(\.timestamp, order: .forward)]
    )
    return (try? modelContext.fetch(descriptor)) ?? []
  }
}
