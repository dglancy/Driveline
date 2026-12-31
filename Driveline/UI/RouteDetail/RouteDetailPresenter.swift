//
//  RouteDetailPresenter.swift
//  Driveline
//
//  Created by Damien Glancy on 16/06/2026.
//

import CoreLocation
import Foundation

struct RouteDetailPresenter {

  // MARK: - Properties

  private let drive: Route

  // MARK: - Lifecycle

  init(route: Route) {
    self.drive = route
  }

  // MARK: - Computed Properties

  var name: String { drive.displayName }
  var dateString: String { drive.startedAt.longDateString() }
  var startPlace: String? { drive.startPlaceName }
  var endPlace: String? { drive.endPlaceName }
  var showsOdometer: Bool {
    !drive.isWalk && (drive.startOdometerMetres != nil || drive.endOdometerMetres != nil)
  }
  var startOdometer: String { formattedOdometer(drive.startOdometerMetres) }
  var endOdometer: String {
    formattedOdometer(drive.endOdometerMetres ?? drive.estimatedEndOdometerMetres)
  }

  private func formattedOdometer(_ metres: Double?) -> String {
    guard let metres else { return String(localized: "Unavailable") }
    return Measurement(value: metres, unit: UnitLength.meters).localizedDistanceString(fractionDigits: 0)
  }

  var departureTime: String { drive.startedAt.clockString() }
  var arrivalTime: String? { drive.endedAt?.clockString() }
  static var shareImageLabel: String {
    String(localized: "Share as Image", comment: "Share drive as an image")
  }
  static var shareVideoLabel: String {
    String(localized: "Share as Video", comment: "Share drive as a cinematic video")
  }

  static func exportProgress(_ progress: Double) -> String {
    progress.formatted(.percent.precision(.fractionLength(0)))
  }

  var showsTopSpeed: Bool { !drive.isWalk }
  var categoryDisplayName: String? { drive.category == .none ? nil : drive.category.displayName }
  var triggerDisplayName: String { drive.trigger.displayName }
  var locationSourceDisplayName: String? {
    let sources = drive.positions?.map { $0.locationSource ?? .unknown } ?? []
    if sources.contains(.carPlay) {
      return String(localized: "CarPlay", comment: "Location source: an external CarPlay accessory")
    }
    if sources.contains(.phone) {
      return String(localized: "Phone", comment: "Location source: the user's phone")
    }
    return nil
  }

  var hasWeather: Bool { drive.startWeather != nil }
  var startWeatherSymbol: String? { drive.startWeather?.symbolName }
  var startWeatherDescription: String? { drive.startWeather?.conditionDescription }
  var startWeatherTemperature: String? { drive.startWeather.map { formatTemperature($0.temperatureCelsius) } }
  var endWeatherSymbol: String? { drive.endWeather?.symbolName }
  var endWeatherDescription: String? { drive.endWeather?.conditionDescription }
  var endWeatherTemperature: String? { drive.endWeather.map { formatTemperature($0.temperatureCelsius) } }

  // MARK: - Accessibility

  var routeAccessibilityLabel: String {
    let stats = RouteStatsPresenter(route: drive)
    let distance = "\(stats.distanceValue) \(stats.distanceUnit)"
    switch (startPlace, endPlace) {
    case let (start?, end?):
      return String(localized: "Route from \(start) to \(end), \(distance)",
                    comment: "Accessibility label summarising a drive's route on the map")
    case let (start?, nil):
      return String(localized: "Route from \(start), \(distance)",
                    comment: "Accessibility label for a route map with only a known start place")
    case let (nil, end?):
      return String(localized: "Route to \(end), \(distance)",
                    comment: "Accessibility label for a route map with only a known end place")
    case (nil, nil):
      return String(localized: "Route, \(distance)",
                    comment: "Accessibility label for a route map with no known place names")
    }
  }

  // MARK: - Route-Derived Formatting

  func topSpeed(maxSpeedMPS: CLLocationSpeed) -> String {
    Measurement(value: maxSpeedMPS, unit: UnitSpeed.metersPerSecond).localizedSpeedString()
  }

  func trackPoints(count: Int) -> String {
    count.formatted()
  }

  // MARK: - Private

  private func formatTemperature(_ celsius: Double) -> String {
    Measurement(value: celsius, unit: UnitTemperature.celsius)
      .formatted(.measurement(width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
  }
}
