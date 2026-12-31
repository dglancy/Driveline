//
//  PreviewSampleData.swift
//  Driveline
//
//  Created by Damien Glancy on 31/05/2026.
//

import Foundation
import SwiftData

enum PreviewSampleData {

  @MainActor
  // MARK: - Actions

  static func previewContainer() -> ModelContainer {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    return try! ModelContainer(for: Drive.self, Weather.self, FuelStop.self, configurations: config) // swiftlint:disable:this force_try
  }

  @MainActor
  static func sampleDrive(in context: ModelContext) -> Route {
    let drive = Route(name: "My happy long weekend to Tahoe in California", trigger: .automatic)
    drive.startedAt = date(daysAgo: 6, hour: 7, minute: 5)
    drive.endedAt = drive.startedAt.addingTimeInterval(3 * 3600 + 28 * 60)
    drive.status = .finished
    drive.startPlaceName = "Home · Sunnyvale"
    drive.endPlaceName = "South Lake Tahoe"
    drive.category = .roadTrip
    context.insert(drive)

    let waypoints: [(Double, Double, Double)] = [
      (37.368, -122.036, 10), (37.450, -121.900, 22), (37.560, -121.750, 28),
      (37.700, -121.500, 31), (37.900, -121.200, 35), (38.100, -120.900, 30),
      (38.300, -120.500, 28), (38.560, -119.980, 15)
    ]
    for (index, (lat, lon, speed)) in waypoints.enumerated() {
      let interval = Double(index) * (3 * 3600 + 28 * 60) / Double(waypoints.count - 1)
      let timestamp = drive.startedAt.addingTimeInterval(interval)
      drive.positions = (drive.positions ?? []) + [position(lat: lat, lon: lon, at: timestamp, speed: speed, in: context)]
    }

    let startWeather = Weather(temperatureCelsius: 18.454545, conditionDescription: "Partly Cloudy", symbolName: "cloud.sun.fill", type: .start)
    let endWeather = Weather(temperatureCelsius: 12.12345, conditionDescription: "Overcast", symbolName: "cloud.fill", type: .end)
    context.insert(startWeather)
    context.insert(endWeather)
    drive.weatherReadings = [startWeather, endWeather]

    return drive
  }

  @MainActor
  static func insertSampleDrives(in context: ModelContext) {
    typealias Coords = (lat: Double, lon: Double)
    let home: Coords = (51.440, -0.102)

    let samples: [(name: String, daysAgo: Int, hour: Int, minute: Int, duration: TimeInterval?,
                   place: String?, end: Coords?, category: Route.Category)] = [
      ("Morning Commute", 0, 8, 12, 1_740, "Home", (51.514, -0.093), .urban),
      ("School Run", 0, 15, 30, nil, nil, nil, .errand),
      ("Evening Errand", 1, 18, 45, 1_200, "Tesco Extra", (51.452, -0.091), .errand),
      ("Lunch Drive", 3, 12, 20, 2_100, nil, (51.459, -0.119), .mixed),
      ("School Run", 3, 8, 10, 840, "School", (51.549, -0.122), .errand),
      ("My happy long weekend to Tahoe in California", 6, 10, 0, 14_400, "Brighton", (50.820, -0.142), .roadTrip),
      ("City Centre Visit", 32, 11, 30, 2_700, "Manchester", (53.480, -2.244), .urban),
      ("Mountain Drive", 68, 9, 0, 10_800, "Snowdonia", (53.120, -4.131), .scenic)
    ]

    for (name, daysAgo, hour, minute, duration, place, end, category) in samples {
      let drive = Route(name: name)
      drive.startedAt = date(daysAgo: daysAgo, hour: hour, minute: minute)
      drive.startPlaceName = place
      drive.category = category
      if let duration {
        drive.endedAt = drive.startedAt.addingTimeInterval(duration)
        drive.status = .finished
      }
      context.insert(drive)
      drive.positions = (drive.positions ?? []) + [position(lat: home.lat, lon: home.lon, at: drive.startedAt, in: context)]
      if let end {
        let endTime = drive.endedAt ?? drive.startedAt.addingTimeInterval(1_800)
        drive.positions = (drive.positions ?? []) + [position(lat: end.lat, lon: end.lon, at: endTime, in: context)]
      }
    }
  }

  // MARK: - Helpers

  private static func date(daysAgo: Int, hour: Int, minute: Int = 0) -> Date {
    let calendar = Calendar.current
    let now = Date.now
    let day = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
    return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? now
  }

  @MainActor
  private static func position(
    lat: Double, lon: Double, at timestamp: Date, speed: Double = 14, in context: ModelContext
  ) -> Position {
    let pos = Position(
      timestamp: timestamp,
      latitude: lat, longitude: lon,
      altitude: 50, horizontalAccuracy: 5, verticalAccuracy: 3,
      course: 0, courseAccuracy: 5, speed: speed, speedAccuracy: 1
    )
    context.insert(pos)
    return pos
  }
}
