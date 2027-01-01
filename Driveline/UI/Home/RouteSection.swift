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
    display(distanceMetres: route.displayDistanceMetres)
  }

  @MainActor
  func display(distanceMetres: Double?) -> RouteRowDisplay {
    let duration = route.endedAt != nil ? route.activeDurationSeconds.localizedHoursMinutesString() : nil
    let distance = distanceMetres.map { Measurement(value: $0, unit: UnitLength.meters).localizedDistanceString() }
    return RouteRowDisplay(
      dateTimeLabel: RouteStatsPresenter(route: route).startTimeLabel,
      formattedDistance: distance ?? "—",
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
