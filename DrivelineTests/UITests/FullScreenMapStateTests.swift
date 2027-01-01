//
//  FullScreenMapStateTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 16/06/2026.
//

import Testing
import Foundation
import MapKit
import SwiftData
import SwiftUI
@testable import Driveline

@Suite("FullScreenMapState")
@MainActor
struct FullScreenMapStateTests {

  // MARK: - coordinates

  @Test
  func coordinatesAreEmptyWithNoPositions() async {
    let model = buildModel(route: Drive(name: "Test Drive"))
    await model.loadRoute()
    #expect(model.coordinateSegments.isEmpty)
  }

  @Test
  func coordinatesCountMatchesPositionCount() async {
    let drive = Drive(name: "Test Drive")
    drive.positions = [makePosition(latitude: 37.0, longitude: -122.0), makePosition(latitude: 38.0, longitude: -121.0)]
    let model = buildModel(route: drive)
    await model.loadRoute()
    #expect(model.coordinateSegments.flatMap { $0 }.count == 2)
  }

  @Test
  func coordinatesPreserveLatitudeAndLongitude() async {
    let drive = Drive(name: "Test Drive")
    drive.positions = [makePosition(latitude: 37.5, longitude: -122.4)]
    let model = buildModel(route: drive)
    await model.loadRoute()
    #expect(model.coordinateSegments[0][0].latitude == 37.5)
    #expect(model.coordinateSegments[0][0].longitude == -122.4)
  }

  // MARK: - cameraPosition

  @Test
  func cameraPositionIsAutomaticWithNoPositions() async {
    let model = buildModel(route: Drive(name: "Test Drive"))
    await model.loadRoute()
    #expect(model.cameraPosition == .automatic)
  }

  @Test
  func cameraPositionIsNotAutomaticWithSinglePosition() async {
    let drive = Drive(name: "Test Drive")
    drive.positions = [makePosition(latitude: 37.0, longitude: -122.0)]
    let model = buildModel(route: drive)
    await model.loadRoute()
    #expect(model.cameraPosition != .automatic)
  }

  @Test
  func loadRouteIsIdempotent() async {
    let drive = Drive(name: "Test Drive")
    drive.positions = [makePosition(latitude: 37.0, longitude: -122.0)]
    let model = buildModel(route: drive)
    await model.loadRoute()
    await model.loadRoute()
    #expect(model.coordinateSegments.flatMap { $0 }.count == 1)
  }

  // MARK: - Helpers

  private func buildModel(route: Drive) -> FullScreenMapState {
    let container = makeRouteTestContainer()
    container.mainContext.insert(route)
    #expect(container.mainContext.saveChanges())
    return FullScreenMapState(route: route, modelContainer: container)
  }
}
