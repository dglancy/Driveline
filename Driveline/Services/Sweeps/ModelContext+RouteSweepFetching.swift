//
//  ModelContext+RouteSweepFetching.swift
//  Driveline
//
//  Created by Damien Glancy on 15/06/2026.
//

import Foundation
import SwiftData

extension ModelContext {
  
  // MARK: - Actions

  nonisolated func isAvailableForSweep(_ route: Route) -> Bool {
    let id = route.id
    let descriptor = FetchDescriptor<Route>(predicate: #Predicate { $0.id == id && $0.deletedAt == nil })
    return (try? ModelContext(container).fetchCount(descriptor)) == 1
  }

  nonisolated func finishedDrives(since cutoff: TimeInterval, needsProcessing: (Route) -> Bool) -> [Route] {
    let cutoffDate = Date().addingTimeInterval(cutoff)
    let descriptor = FetchDescriptor<Route>(
      predicate: #Predicate<Route> { drive in
        drive.deletedAt == nil && drive.startedAt >= cutoffDate
      }
    )
    guard let drives = try? fetch(descriptor) else { return [] }
    return drives.filter { $0.status == .finished && needsProcessing($0) }
  }
}
