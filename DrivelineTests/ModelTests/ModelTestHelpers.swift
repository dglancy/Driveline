//
//  ModelTestHelpers.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 30/05/2026.
//

@testable import Driveline
import Foundation
import SwiftData

// MARK: - Helpers

func makePosition(latitude: Double, longitude: Double, timestamp: Date = .now, speed: Double = 14) -> Position {
  Position(
    timestamp: timestamp,
    latitude: latitude,
    longitude: longitude,
    altitude: 50,
    horizontalAccuracy: 5,
    verticalAccuracy: 3,
    course: 0,
    courseAccuracy: 5,
    speed: speed,
    speedAccuracy: 1
  )
}

func makeRouteTestContainer() -> ModelContainer {
  let schema = Schema([Drive.self, Position.self, Weather.self])
  let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
  return try! ModelContainer(for: schema, configurations: [configuration])
}
