//
//  WeatherSweepService.swift
//  Driveline
//
//  Created by Damien Glancy on 07/06/2026.
//

import CoreLocation
import Foundation
import SwiftData

@ModelActor
actor WeatherSweepService: SweepServiceProtocol {

  // MARK: - Properties

  private var weatherService: any WeatherFetchServiceProtocol = WeatherFetchService()
  private var isSweeping = false
  nonisolated var taskIdentifier: String { Constants.Configuration.weatherSweepTaskIdentifier }

  // MARK: - Configuration

  func configure(weatherService: any WeatherFetchServiceProtocol) {
    self.weatherService = weatherService
  }

  // MARK: - Actions

  func sweep() async {
    guard !isSweeping else { return }
    isSweeping = true
    defer { isSweeping = false }

    let needsProcessing = modelContext.finishedDrives(since: Constants.Configuration.driveWeatherSweepCutoff) {
      $0.startWeather == nil || $0.endWeather == nil
    }

    drives: for drive in needsProcessing {
      guard !Task.isCancelled else { return }
      let positions = drive.orderedPositions
      for type in [Weather.WeatherType.start, .end] {
        let isStart = type == .start
        guard (isStart ? drive.startWeather : drive.endWeather) == nil,
              let position = isStart ? positions.first : positions.last,
              let date = isStart ? drive.startedAt : drive.endedAt else { continue }
        let location = CLLocation(latitude: position.latitude, longitude: position.longitude)
        let weather = try? await weatherService.fetchWeather(at: location, type: type, date: date)
        guard !Task.isCancelled, modelContext.isAvailableForSweep(drive) else {
          modelContext.rollback()
          continue drives
        }
        if let weather {
          drive.weatherReadings = (drive.weatherReadings ?? []) + [weather]
        }
      }
      modelContext.saveChanges("weather sweep")
    }
  }
}
