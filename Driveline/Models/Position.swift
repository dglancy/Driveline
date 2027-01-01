//
//  Position.swift
//  Driveline
//
//  Created by Damien Glancy on 30/05/2026.
//

import Foundation
import CoreLocation
import SwiftData

@Model
final class Position {

  // MARK: - Types

  enum LocationSource: String, Codable {
    case phone
    case carPlay = "carplay"
    case unknown

    init(isProducedByAccessory: Bool) {
      self = isProducedByAccessory ? .carPlay : .phone
    }
  }

  // MARK: - Properties

  var timestamp: Date = Date()
  var latitude: CLLocationDegrees = 0
  var longitude: CLLocationDegrees = 0
  var altitude: CLLocationDistance = 0
  var horizontalAccuracy: CLLocationAccuracy = 0
  var verticalAccuracy: CLLocationAccuracy = 0
  var course: CLLocationDirection = 0
  var courseAccuracy: CLLocationDirectionAccuracy = 0
  var speed: CLLocationSpeed = 0
  var speedAccuracy: CLLocationSpeedAccuracy = 0
  var locationSource: LocationSource?

  var drive: Drive?

  // MARK: - Computed Property

  var location: CLLocation {
    CLLocation(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), altitude: altitude,
               horizontalAccuracy: horizontalAccuracy, verticalAccuracy: verticalAccuracy, course: course,
               courseAccuracy: courseAccuracy, speed: speed, speedAccuracy: speedAccuracy, timestamp: timestamp)
  }

  // MARK: - Lifecycle

  init(
    timestamp: Date = .now,
    latitude: CLLocationDegrees,
    longitude: CLLocationDegrees,
    altitude: CLLocationDistance,
    horizontalAccuracy: CLLocationAccuracy,
    verticalAccuracy: CLLocationAccuracy,
    course: CLLocationDirection,
    courseAccuracy: CLLocationDirectionAccuracy,
    speed: CLLocationSpeed,
    speedAccuracy: CLLocationSpeedAccuracy,
    locationSource: LocationSource = .unknown
  ) {
    self.timestamp = timestamp
    self.latitude = latitude
    self.longitude = longitude
    self.altitude = altitude
    self.horizontalAccuracy = horizontalAccuracy
    self.verticalAccuracy = verticalAccuracy
    self.course = course
    self.courseAccuracy = courseAccuracy
    self.speed = speed
    self.speedAccuracy = speedAccuracy
    self.locationSource = locationSource
  }

  // MARK: - Track segments

  nonisolated static func segments(from positions: [Position]) -> [[Position]] {
    guard !positions.isEmpty else { return [] }
    var segments: [[Position]] = [[positions[0]]]
    for i in 1..<positions.count {
      let gap = positions[i].timestamp.timeIntervalSince(positions[i - 1].timestamp)
      if gap > Constants.Configuration.trackSegmentGapThreshold {
        segments.append([positions[i]])
      } else {
        segments[segments.count - 1].append(positions[i])
      }
    }
    return segments
  }
}

extension ModelContext {

  nonisolated func orderedPositions(forDriveID driveID: UUID) -> [Position] {
    let descriptor = FetchDescriptor<Position>(
      predicate: #Predicate { $0.drive?.id == driveID },
      sortBy: [SortDescriptor(\.timestamp, order: .forward)]
    )
    return (try? fetch(descriptor)) ?? []
  }
}
