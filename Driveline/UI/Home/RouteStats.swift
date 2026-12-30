//
//  RouteStats.swift
//  Driveline
//
//  Created by Damien Glancy on 16/06/2026.
//

import Foundation

@MainActor
struct RouteStats {

  // MARK: - Properties

  let driveCount: Int
  let totalDistanceMetres: Double

  // MARK: - Lifecycle

  init(routes: [Route]) {
    driveCount = routes.count
    totalDistanceMetres = routes.reduce(0.0) { $0 + $1.displayDistanceMetres }
  }

  // MARK: - Convenience

  static func recent(from routes: [Route]) -> RouteStats {
    let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .now
    return RouteStats(routes: routes.filter { $0.startedAt >= cutoff })
  }

  static func allTime(from routes: [Route]) -> RouteStats {
    RouteStats(routes: routes)
  }
}
