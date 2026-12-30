//
//  RouteDuplicationTests.swift
//  Driveline
//
//  Created by Damien Glancy on 28/12/2026.
//

@testable import Driveline
import Foundation
import SwiftData
import Testing

@MainActor
final class RouteDuplicationTests: SwiftDataBaseTestCase {

  @Test
  func duplicatePersistsIndependentDriveAndRelatedRecords() throws {
    let context = try #require(context)
    let drive = Drive(name: "Coastal Drive", trigger: .automatic)
    drive.startedAt = Date(timeIntervalSince1970: 1_000)
    drive.endedAt = drive.startedAt.addingTimeInterval(600)
    drive.startPlaceName = "Start"
    drive.endPlaceName = "End"
    drive.status = .finished
    drive.category = .scenic
    drive.categoryModelVersion = 2
    drive.accumulatedDistanceMetres = 5_000
    let position = Position(
      timestamp: drive.startedAt, latitude: 53.3, longitude: -6.2, altitude: 42,
      horizontalAccuracy: 5, verticalAccuracy: 8, course: 90, courseAccuracy: 3,
      speed: 15, speedAccuracy: 2
    )
    position.locationSource = nil
    let weather = Weather(temperatureCelsius: 14, conditionDescription: "Clear", symbolName: "sun.max", type: .start)
    weather.recordedAt = drive.startedAt
    drive.positions = [position]
    drive.weatherReadings = [weather]
    context.insert(drive)

    let copy = try #require(RouteDuplication.duplicate(drive, in: context))
    #expect(copy.id != drive.id)
    #expect(copy.name == String(localized: "Copy of \(drive.displayName)"))
    #expect(copy.startedAt == drive.startedAt)
    #expect(copy.endedAt == drive.endedAt)
    #expect(copy.startPlaceName == drive.startPlaceName)
    #expect(copy.endPlaceName == drive.endPlaceName)
    #expect(copy.trigger == drive.trigger)
    #expect(copy.status == .finished)
    #expect(copy.category == drive.category)
    #expect(copy.categoryModelVersion == drive.categoryModelVersion)
    #expect(copy.accumulatedDistanceMetres == drive.accumulatedDistanceMetres)

    let copiedPosition = try #require(copy.positions?.first)
    let copiedWeather = try #require(copy.weatherReadings?.first)
    #expect(copiedPosition.persistentModelID != position.persistentModelID)
    #expect(copiedPosition.timestamp == position.timestamp)
    #expect(copiedPosition.latitude == position.latitude)
    #expect(copiedPosition.longitude == position.longitude)
    #expect(copiedPosition.speed == position.speed)
    #expect(copiedPosition.locationSource == nil)
    #expect(copiedWeather.persistentModelID != weather.persistentModelID)
    #expect(copiedWeather.recordedAt == weather.recordedAt)
    #expect(copiedWeather.temperatureCelsius == weather.temperatureCelsius)
    #expect(copiedWeather.conditionDescription == weather.conditionDescription)
    #expect(copiedWeather.symbolName == weather.symbolName)
    #expect(copiedWeather.type == weather.type)
    #expect(try ModelContext(context.container).fetchCount(FetchDescriptor<Drive>()) == 2)

    context.delete(copy)
    #expect(context.saveChanges())
    #expect(try context.fetchCount(FetchDescriptor<Position>()) == 1)
    #expect(try context.fetchCount(FetchDescriptor<Weather>()) == 1)
    #expect(drive.positions?.first === position)
    #expect(drive.weatherReadings?.first === weather)
  }

  @Test
  func duplicatePersistsAllSelectedDrives() throws {
    let context = try #require(self.context)
    let first = Drive(name: "First")
    let second = Drive(name: "Second")
    first.status = .finished
    second.status = .finished
    context.insert(first)
    context.insert(second)

    let copies = try #require(RouteDuplication.duplicate([first, second], in: context))
    #expect(copies.count == 2)
    #expect(Set(copies.map(\.id)).isDisjoint(with: [first.id, second.id]))
    #expect(try ModelContext(context.container).fetchCount(FetchDescriptor<Drive>()) == 4)
  }

  @Test
  func duplicateRejectsMixedSelectionWithoutCreatingPartialCopies() throws {
    let context = try #require(self.context)
    let finished = Drive()
    finished.status = .finished
    let recording = Drive()
    context.insert(finished)
    context.insert(recording)

    #expect(RouteDuplication.duplicate([finished, recording], in: context) == nil)
    #expect(try context.fetchCount(FetchDescriptor<Drive>()) == 2)
  }

  @Test
  func duplicateRejectsActiveRecording() throws {
    let context = try #require(context)
    let drive = Drive()
    context.insert(drive)

    #expect(RouteDuplication.duplicate(drive, in: context) == nil)
    #expect(try context.fetchCount(FetchDescriptor<Drive>()) == 1)
  }
}
