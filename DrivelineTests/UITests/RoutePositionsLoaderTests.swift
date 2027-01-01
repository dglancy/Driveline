//
//  RoutePositionsLoaderTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 14/06/2026.
//

import Testing
import Foundation
import CoreLocation
import SwiftData
@testable import Driveline

@Suite("DrivePositionsLoader")
@MainActor
struct RoutePositionsLoaderTests {

  @Test
  func returnsEmptyForDriveWithNoPositions() async {
    let container = makeRouteTestContainer()
    let drive = Drive(name: "Test Drive")
    container.mainContext.insert(drive)
    #expect(container.mainContext.saveChanges())

    let loader = RoutePositionsLoader(modelContainer: container)
    let segments = await loader.simplifiedCoordinates(forDriveID: drive.id, toleranceMeters: 5)
    #expect(segments.isEmpty)
  }

  @Test
  func returnsCoordinatesOrderedByTimestamp() async {
    let container = makeRouteTestContainer()
    let drive = Drive(name: "Test Drive")
    drive.positions = [
      makePosition(latitude: 38.0, longitude: -121.0, timestamp: Date(timeIntervalSinceReferenceDate: 50)),
      makePosition(latitude: 37.0, longitude: -122.0, timestamp: Date(timeIntervalSinceReferenceDate: 0))
    ]
    container.mainContext.insert(drive)
    #expect(container.mainContext.saveChanges())

    let loader = RoutePositionsLoader(modelContainer: container)
    let segments = await loader.simplifiedCoordinates(forDriveID: drive.id, toleranceMeters: 0)
    #expect(segments.count == 1)
    #expect(segments[0].count == 2)
    #expect(segments[0][0].latitude == 37.0)
    #expect(segments[0][1].latitude == 38.0)
  }

  @Test
  func onlyReturnsCoordinatesForRequestedDrive() async {
    let container = makeRouteTestContainer()
    let drive = Drive(name: "Test Drive")
    drive.positions = [makePosition(latitude: 37.0, longitude: -122.0, timestamp: .now)]

    let otherDrive = Drive(name: "Test Drive")
    otherDrive.positions = [makePosition(latitude: 51.5, longitude: -0.1, timestamp: .now)]

    container.mainContext.insert(drive)
    container.mainContext.insert(otherDrive)
    #expect(container.mainContext.saveChanges())

    let loader = RoutePositionsLoader(modelContainer: container)
    let segments = await loader.simplifiedCoordinates(forDriveID: drive.id, toleranceMeters: 0)
    #expect(segments.count == 1)
    #expect(segments[0].count == 1)
    #expect(segments[0][0].latitude == 37.0)
  }

  @Test
  func splitsIntoMultipleSegmentsWhenGapExceedsThreshold() async {
    let container = makeRouteTestContainer()
    let drive = Drive(name: "Test Drive")
    let base = Date(timeIntervalSinceReferenceDate: 0)
    drive.positions = [
      makePosition(latitude: 37.0, longitude: -122.0, timestamp: base),
      makePosition(latitude: 37.001, longitude: -122.0, timestamp: base.addingTimeInterval(1)),
      makePosition(latitude: 38.0, longitude: -121.0, timestamp: base.addingTimeInterval(120))
    ]
    container.mainContext.insert(drive)
    #expect(container.mainContext.saveChanges())

    let loader = RoutePositionsLoader(modelContainer: container)
    let segments = await loader.simplifiedCoordinates(forDriveID: drive.id, toleranceMeters: 0)
    #expect(segments.count == 2)
    #expect(segments[0].count == 2)
    #expect(segments[1].count == 1)
  }

  @Test
  func keepsSingleSegmentWhenGapIsBelowThreshold() async {
    let container = makeRouteTestContainer()
    let drive = Drive(name: "Test Drive")
    let base = Date(timeIntervalSinceReferenceDate: 0)
    drive.positions = [
      makePosition(latitude: 37.0, longitude: -122.0, timestamp: base),
      makePosition(latitude: 37.001, longitude: -122.0, timestamp: base.addingTimeInterval(59))
    ]
    container.mainContext.insert(drive)
    #expect(container.mainContext.saveChanges())

    let loader = RoutePositionsLoader(modelContainer: container)
    let segments = await loader.simplifiedCoordinates(forDriveID: drive.id, toleranceMeters: 0)
    #expect(segments.count == 1)
    #expect(segments[0].count == 2)
  }

  // MARK: - routeData

  @Test
  func routeDataReturnsZeroCountAndSpeedForDriveWithNoPositions() async {
    let container = makeRouteTestContainer()
    let drive = Drive(name: "Test Drive")
    container.mainContext.insert(drive)
    #expect(container.mainContext.saveChanges())

    let loader = RoutePositionsLoader(modelContainer: container)
    let routeData = await loader.routeData(forDriveID: drive.id, toleranceMeters: 5)
    #expect(routeData.segments.isEmpty)
    #expect(routeData.positionCount == 0)
    #expect(routeData.maxSpeedMetresPerSecond == 0)
  }

  @Test
  func routeDataReturnsPositionCountAndMaxSpeed() async {
    let container = makeRouteTestContainer()
    let drive = Drive(name: "Test Drive")
    drive.positions = [
      makePosition(latitude: 37.0, longitude: -122.0, timestamp: Date(timeIntervalSinceReferenceDate: 100), speed: 5),
      makePosition(latitude: 38.0, longitude: -121.0, timestamp: Date(timeIntervalSinceReferenceDate: 200), speed: 20)
    ]
    container.mainContext.insert(drive)
    #expect(container.mainContext.saveChanges())

    let loader = RoutePositionsLoader(modelContainer: container)
    let routeData = await loader.routeData(forDriveID: drive.id, toleranceMeters: 0)
    #expect(routeData.positionCount == 2)
    #expect(routeData.maxSpeedMetresPerSecond == 20)
    #expect(routeData.segments.flatMap { $0 }.count == 2)
  }

  @Test
  func bothLoadersSplitOnlyBeyondTheGapThreshold() async {
    let container = makeRouteTestContainer()
    let drive = Drive(name: "Test Drive")
    let gap = Constants.Configuration.trackSegmentGapThreshold
    drive.positions = [0, gap, 2 * gap + 1, 3 * gap + 2].enumerated().map { index, offset in
      makePosition(latitude: Double(index), longitude: 0, timestamp: Date(timeIntervalSinceReferenceDate: offset))
    }
    container.mainContext.insert(drive)
    #expect(container.mainContext.saveChanges())

    let loader = RoutePositionsLoader(modelContainer: container)
    let coordinates = await loader.simplifiedCoordinates(forDriveID: drive.id, toleranceMeters: 0)
    let data = await loader.routeData(forDriveID: drive.id, toleranceMeters: 0)
    #expect(coordinates.map { $0.map(\.latitude) } == [[0, 1], [2], [3]])
    #expect(data.segments.map { $0.map(\.latitude) } == [[0, 1], [2], [3]])
  }
}
