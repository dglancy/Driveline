//
//  PlaceNameSweepService.swift
//  Driveline
//
//  Created by Damien Glancy on 07/06/2026.
//

import CoreLocation
import Foundation
import SwiftData

@ModelActor
actor PlaceNameSweepService: SweepServiceProtocol {

  // MARK: - Properties

  private var geocodingService: any GeocodingServiceProtocol = GeocodingService()
  private var spotlightIndexingService: SpotlightIndexingService?
  private var isSweeping = false
  nonisolated var taskIdentifier: String { Constants.Configuration.placeNameSweepTaskIdentifier }

  // MARK: - Configuration

  func configure(geocodingService: any GeocodingServiceProtocol) {
    self.geocodingService = geocodingService
  }

  func configure(spotlightIndexingService: SpotlightIndexingService?) {
    self.spotlightIndexingService = spotlightIndexingService
  }

  // MARK: - Actions

  func sweep() async {
    guard !isSweeping else { return }
    isSweeping = true
    defer { isSweeping = false }

    let needsProcessing = modelContext.finishedDrives(since: Constants.Configuration.drivePlaceNameSweepCutoff) {
      $0.startPlaceName == nil || $0.endPlaceName == nil
    }

    drives: for drive in needsProcessing {
      guard !Task.isCancelled else { return }
      let positions = drive.orderedPositions
      let endpoints = [(\Drive.startPlaceName, positions.first), (\Drive.endPlaceName, positions.last)]
      for (name, position) in endpoints {
        guard drive[keyPath: name] == nil, let position else { continue }
        let location = CLLocation(latitude: position.latitude, longitude: position.longitude)
        let placeName = await geocodingService.reverseGeocode(location: location)
        guard !Task.isCancelled, modelContext.isAvailableForSweep(drive) else {
          modelContext.rollback()
          continue drives
        }
        drive[keyPath: name] = placeName
      }
      modelContext.saveChanges("place name sweep")
      let item = SpotlightIndexingService.searchableItem(for: drive)
      await spotlightIndexingService?.indexItems([item])
    }
  }
}
