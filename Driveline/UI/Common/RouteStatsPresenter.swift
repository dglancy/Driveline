//
//  RouteStatsPresenter.swift
//  Driveline
//
//  Created by Damien Glancy on 31/05/2026.
//

import Foundation

struct RouteStatsPresenter {

  // MARK: - Properties

  private let drive: Route

  // MARK: - Lifecycle

  init(route: Route) {
    self.drive = route
  }

  // MARK: - Computed Properties

  var distanceValue: String {
    Measurement(value: drive.displayDistanceMetres, unit: UnitLength.meters).localizedDistanceValueString()
  }
  var distanceUnit: String {
    Measurement(value: drive.displayDistanceMetres, unit: UnitLength.meters).localizedDistanceUnitSymbol()
  }
  var durationValue: String { drive.activeDurationSeconds.localizedHoursMinutesString() }
  var durationUnit: String { String(localized: "active", comment: "Label for the active driving duration stat") }
  var avgSpeedValue: String {
    guard !drive.isWalk else { return "--" }
    return Measurement(value: drive.displayAvgSpeedMetresPerSecond, unit: UnitSpeed.metersPerSecond).localizedSpeedValueString()
  }
  var avgSpeedUnit: String {
    guard !drive.isWalk else { return "" }
    return Measurement(value: drive.displayAvgSpeedMetresPerSecond, unit: UnitSpeed.metersPerSecond).localizedSpeedUnitSymbol()
  }

  var startTimeLabel: String {
    let datePart = drive.startedAt.abbreviatedMonthAndDay()
    let timePart = drive.startedAt.clockString()
    return String(localized: "\(datePart) · \(timePart)", comment: "Drive start date and time, e.g. '5 Jun · 09:41'. Translators may change the separator.")
  }
}
