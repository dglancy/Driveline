//
//  MergeRoutesPresenter.swift
//  Driveline
//
//  Created by Damien Glancy on 16/06/2026.
//

import Foundation

@MainActor
struct MergeRoutesPresenter {

  // MARK: - Properties

  private let drives: [Route]

  // MARK: - Lifecycle

  init(routes: [Route]) {
    precondition(routes.count == 2)
    self.drives = routes
  }

  // MARK: - Computed Properties

  private var isWalk: Bool { drives[0].isWalk }

  var title: String {
    isWalk ? String(localized: "Merge Walks") : String(localized: "Merge Drives", comment: "Merge sheet navigation title")
  }

  var nameTitle: String {
    isWalk ? String(localized: "Merged Walk Name") : String(localized: "Merged Drive Name", comment: "Merge name section header")
  }

  var namePlaceholder: String {
    isWalk ? String(localized: "Walk name") : String(localized: "Drive name", comment: "Merge name text field placeholder")
  }

  var progressLabel: String {
    isWalk ? String(localized: "Merging walks") : String(localized: "Merging drives", comment: "Accessibility label for the merge progress indicator")
  }

  var disclaimer: String {
    isWalk
      ? String(localized: "The two walks are joined end-to-end in this order. The original walks are removed and can't be restored.")
      : String(localized: "The two drives are joined end-to-end in this order. The original drives are removed and can't be restored.",
               comment: "Merge disclaimer about track joining and deletion")
  }

  var firstDisplay: RouteRowDisplay { makeDisplay(for: drives[0]) }
  var secondDisplay: RouteRowDisplay { makeDisplay(for: drives[1]) }

  var formattedTotalDistance: String {
    Measurement(
      value: drives[0].distanceMetres + drives[1].distanceMetres,
      unit: UnitLength.meters
    ).localizedDistanceString()
  }

  var formattedTotalDuration: String {
    (drives[0].activeDurationSeconds + drives[1].activeDurationSeconds).localizedHoursMinutesString()
  }

  var formattedTotalPositionCount: String {
    ((drives[0].positions?.count ?? 0) + (drives[1].positions?.count ?? 0)).formatted()
  }

  // MARK: - Static

  static func defaultMergedName(for routes: [Route]) -> String {
    String(
      localized: "\(routes[0].displayName) + \(routes[1].displayName)",
      comment: "Default name for a merged drive, combining two drive names with a plus sign"
    )
  }

  // MARK: - Private

  private func makeDisplay(for route: Route) -> RouteRowDisplay {
    let parts: [String?] = [RouteStatsPresenter(route: route).startTimeLabel, route.startPlaceName]
    return RouteRowDisplay(
      dateTimeLabel: parts.compactMap { $0 }.joined(separator: " · "),
      formattedDistance: Measurement(value: route.distanceMetres, unit: UnitLength.meters).localizedDistanceString(),
      formattedDuration: route.activeDurationSeconds.localizedHoursMinutesString(),
      iconName: RouteRowDisplay.iconName(for: route.startedAt)
    )
  }
}
