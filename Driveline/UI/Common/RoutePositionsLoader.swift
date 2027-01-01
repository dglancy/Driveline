//
//  RoutePositionsLoader.swift
//  Driveline
//
//  Created by Damien Glancy on 14/06/2026.
//

import CoreLocation
import Foundation
import SwiftData

// MARK: - RouteData

struct RouteData: Sendable {

  // MARK: - Properties

  let segments: [[CLLocationCoordinate2D]]
  let positionCount: Int
  let maxSpeedMetresPerSecond: CLLocationSpeed
}

// MARK: - DrivePositionLoader

@ModelActor
actor RoutePositionsLoader {

  // MARK: - Actions

  func simplifiedCoordinates(forDriveID driveID: UUID, toleranceMeters: Double) -> [[CLLocationCoordinate2D]] {
    let positions = modelContext.orderedPositions(forDriveID: driveID)
    return simplifiedCoordinates(from: positions, toleranceMeters: toleranceMeters)
  }

  func routeData(forDriveID driveID: UUID, toleranceMeters: Double) -> RouteData {
    let positions = modelContext.orderedPositions(forDriveID: driveID)
    let segments = simplifiedCoordinates(from: positions, toleranceMeters: toleranceMeters)
    let maxSpeed = max(0, positions.map(\.speed).max() ?? 0)
    return RouteData(segments: segments, positionCount: positions.count, maxSpeedMetresPerSecond: maxSpeed)
  }

  // MARK: - Private

  private func simplifiedCoordinates(from positions: [Position], toleranceMeters: Double) -> [[CLLocationCoordinate2D]] {
    Position.segments(from: positions).map { segment in
      let coords = segment.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
      return PolylineSimplifier.simplify(coords, toleranceMeters: toleranceMeters)
    }
  }
}
