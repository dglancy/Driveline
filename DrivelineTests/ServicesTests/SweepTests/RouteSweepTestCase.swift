//
//  RouteSweepTestCase.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

@testable import Driveline
import CoreLocation
import Foundation
import SwiftData
import Testing

@MainActor
class RouteSweepTestCase: SwiftDataBaseTestCase {

  // MARK: - Helpers

  func makePosition(latitude: CLLocationDegrees = 51.5, longitude: CLLocationDegrees = -0.1) -> Position {
    Position(latitude: latitude, longitude: longitude, altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5, course: 0, courseAccuracy: 0, speed: 0, speedAccuracy: 0)
  }

  @discardableResult
  func insertFinishedDrive(
    startedAt: Date = .now,
    endedAt: Date = .now,
    startPlaceName: String? = nil,
    endPlaceName: String? = nil,
    weatherReadings: [Weather] = [],
    positions: [Position] = []
  ) throws -> Drive {
    let drive = Drive(trigger: .manual)
    drive.status = .finished
    drive.startedAt = startedAt
    drive.endedAt = endedAt
    drive.startPlaceName = startPlaceName
    drive.endPlaceName = endPlaceName
    context!.insert(drive)
    for position in positions {
      context!.insert(position)
    }
    if !positions.isEmpty {
      drive.positions = positions
    }
    for weather in weatherReadings {
      context!.insert(weather)
    }
    if !weatherReadings.isEmpty {
      drive.weatherReadings = weatherReadings
    }
    try #require(context!.saveChanges())
    return drive
  }
}
