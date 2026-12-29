//
//  DriveDuplication.swift
//  Driveline
//
//  Created by Damien Glancy on 28/12/2026.
//

import Foundation
import SwiftData

enum DriveDuplication {

  // MARK: - Actions

  @MainActor
  static func duplicate(_ drive: Drive, in context: ModelContext) -> Drive? {
    guard drive.status == .finished else { return nil }

    let copy = Drive(
      name: String(localized: "Copy of \(drive.displayName)", comment: "Name of a duplicated drive"),
      trigger: drive.trigger
    )
    copy.startedAt = drive.startedAt
    copy.endedAt = drive.endedAt
    copy.startPlaceName = drive.startPlaceName
    copy.endPlaceName = drive.endPlaceName
    copy.status = .finished
    copy.category = drive.category
    copy.categoryModelVersion = drive.categoryModelVersion
    copy.accumulatedDistanceMetres = drive.accumulatedDistanceMetres
    copy.positions = drive.positions?.map(duplicatePosition)
    copy.weatherReadings = drive.weatherReadings?.map(duplicateWeather)

    context.insert(copy)
    guard context.saveChanges("duplicate drive") else {
      context.delete(copy)
      return nil
    }
    return copy
  }

  // MARK: - Private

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
