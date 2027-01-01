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
  let isDistancePending: Bool

  // MARK: - Lifecycle

  init(routes: [Route], distance: (Route) -> Double? = { $0.displayDistanceMetres }) {
    driveCount = routes.count
    var total = 0.0
    for route in routes {
      guard let metres = distance(route) else {
        totalDistanceMetres = 0
        isDistancePending = true
        return
      }
      total += metres
    }
    totalDistanceMetres = total
    isDistancePending = false
  }

  // MARK: - Convenience

  static func recent(from routes: [Route], distance: (Route) -> Double? = { $0.displayDistanceMetres }) -> RouteStats {
    let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .now
    return RouteStats(routes: routes.filter { $0.startedAt >= cutoff }, distance: distance)
  }

  static func allTime(from routes: [Route], distance: (Route) -> Double? = { $0.displayDistanceMetres }) -> RouteStats {
    RouteStats(routes: routes, distance: distance)
  }
}
