//
//  RouteDuplication.swift
//  Driveline
//
//  Created by Damien Glancy on 28/12/2026.
//

import Foundation
import SwiftData

enum RouteDuplication {

  // MARK: - Actions

  @MainActor
  static func duplicate(_ route: Route, in context: ModelContext) -> Route? {
    duplicate([route], in: context)?.first
  }

  @MainActor
  static func duplicate(_ routes: [Route], in context: ModelContext) -> [Route]? {
    guard !routes.isEmpty, routes.allSatisfy({ $0.status == .finished && $0.deletedAt == nil }) else { return nil }

    let copies = routes.map(makeCopy)
    copies.forEach { context.insert($0) }
    guard context.saveChanges("duplicate drives") else {
      copies.forEach { context.delete($0) }
      return nil
    }
    return copies
  }

  // MARK: - Private

  private static func makeCopy(_ route: Route) -> Route {
    let copy = Route(
      name: String(localized: "Copy of \(route.displayName)", comment: "Name of a duplicated drive"),
      trigger: route.trigger
    )
    copy.startedAt = route.startedAt
    copy.endedAt = route.endedAt
    copy.startPlaceName = route.startPlaceName
    copy.endPlaceName = route.endPlaceName
    copy.status = .finished
    copy.category = route.category
    copy.categoryModelVersion = route.categoryModelVersion
    copy.accumulatedDistanceMetres = route.accumulatedDistanceMetres
    copy.positions = route.positions?.map(duplicatePosition)
    copy.weatherReadings = route.weatherReadings?.map(duplicateWeather)

    return copy
  }

  private static func duplicatePosition(_ position: Position) -> Position {
    let copy = Position(
      timestamp: position.timestamp,
      latitude: position.latitude,
      longitude: position.longitude,
      altitude: position.altitude,
      horizontalAccuracy: position.horizontalAccuracy,
      verticalAccuracy: position.verticalAccuracy,
      course: position.course,
      courseAccuracy: position.courseAccuracy,
      speed: position.speed,
      speedAccuracy: position.speedAccuracy
    )
    copy.locationSource = position.locationSource
    return copy
  }

  private static func duplicateWeather(_ weather: Weather) -> Weather {
    let copy = Weather(
      temperatureCelsius: weather.temperatureCelsius,
      conditionDescription: weather.conditionDescription,
      symbolName: weather.symbolName,
      type: weather.type
    )
    copy.recordedAt = weather.recordedAt
    return copy
  }
}
