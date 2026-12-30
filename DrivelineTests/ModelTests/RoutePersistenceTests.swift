//
//  RoutePersistenceTests.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

@testable import Driveline
import Foundation
import SwiftData
import Testing

@MainActor
struct RoutePersistenceTests {

  @Test
  func routeReadsExistingDriveStoreWithoutChangingEntityName() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storeURL = directory.appending(path: "default.store")
    let ids = try writeDriveStore(at: storeURL)

    let schema = Schema([Route.self, Position.self, Weather.self])
    #expect(Set(schema.entities.map(\.name)) == Set(["Drive", "Position", "Weather"]))
    let container = try openStore(at: storeURL, schema: schema)
    let context = ModelContext(container)
    let routes = try context.fetch(FetchDescriptor<Route>())
    #expect(routes.count == 2)

    let drive = try #require(routes.first { $0.id == ids.drive })
    let walk = try #require(routes.first { $0.id == ids.walk })
    #expect(drive.category == .scenic)
    #expect(walk.category == .walk)
    for (route, latitude) in [(drive, 53.0), (walk, 54.0)] {
      let position = try #require(route.positions?.first)
      let weather = try #require(route.startWeather)
      #expect(position.latitude == latitude)
      #expect(position.drive?.id == route.id)
      #expect(weather.temperatureCelsius == latitude - 40)
      #expect(weather.drive?.id == route.id)
    }
  }

  private func writeDriveStore(at url: URL) throws -> (drive: UUID, walk: UUID) {
    let schema = Schema([Drive.self, Position.self, Weather.self])
    let container = try openStore(at: url, schema: schema)
    let context = ModelContext(container)
    let drive = Drive(name: "Drive")
    drive.category = .scenic
    let walk = Drive(name: "Walk")
    walk.category = .walk

    for (record, latitude) in [(drive, 53.0), (walk, 54.0)] {
      context.insert(record)
      record.status = .finished
      record.endedAt = .now
      record.positions = [
        Position(
          latitude: latitude, longitude: -6, altitude: 0,
          horizontalAccuracy: 5, verticalAccuracy: 5, course: 0,
          courseAccuracy: 5, speed: 0, speedAccuracy: 1
        )
      ]
      record.weatherReadings = [
        Weather(temperatureCelsius: latitude - 40, conditionDescription: "Clear", symbolName: "sun.max", type: .start)
      ]
    }

    try #require(context.saveChanges("writing compatibility test store"))
    return (drive.id, walk.id)
  }

  private func openStore(at url: URL, schema: Schema) throws -> ModelContainer {
    let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    return try ModelContainer(for: schema, configurations: [configuration])
  }
}
