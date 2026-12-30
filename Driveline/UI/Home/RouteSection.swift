//
//  RouteSection.swift
//  Driveline
//
//  Created by Damien Glancy on 16/06/2026.
//

import Foundation

struct RouteRow: Identifiable {

  // MARK: - Properties

  let route: Route
  var id: UUID { route.id }

  // MARK: - Computed Properties

  var categoryLabel: String? {
    route.category == .none ? nil : route.category.displayName
  }

  @MainActor
  var display: RouteRowDisplay {
    let duration = route.endedAt != nil ? route.activeDurationSeconds.localizedHoursMinutesString() : nil
    let distance = Measurement(value: route.displayDistanceMetres, unit: UnitLength.meters)
    return RouteRowDisplay(
      dateTimeLabel: RouteStatsPresenter(route: route).startTimeLabel,
      formattedDistance: distance.localizedDistanceString(),
      formattedDuration: duration,
      iconName: RouteRowDisplay.iconName(for: route.startedAt)
    )
  }
}

struct RouteSection: Identifiable {

  // MARK: - Computed Properties

  var id: String { title }

  // MARK: - Properties

  let title: String
  let rows: [RouteRow]
}
