//
//  FuelLogService.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreLocation
import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class FuelLogService {

  // MARK: - Properties

  private let modelContext: ModelContext
  private let locationService: LocationService
  private let adapter: any OdometerReadingService
  private var isReadingOdometer = false
  private var resolvingLocationIDs: Set<PersistentIdentifier> = []

  // MARK: - Lifecycle

  init(modelContext: ModelContext, locationService: LocationService, adapter: any OdometerReadingService) {
    self.modelContext = modelContext
    self.locationService = locationService
    self.adapter = adapter
  }

  // MARK: - Actions

  func captureLocation() async -> CLLocation? {
    guard !Driveline.isUITesting() else { return nil }
    return await locationService.fuelStopLocation()
  }

  func enrich(_ stop: FuelStop, requestID: UUID, locationTask: Task<CLLocation?, Never>?) async {
    guard let location = await locationTask?.value else {
      guard stop.metadataRequestID == requestID else { return }
      stop.metadataRequestID = nil
      modelContext.saveChanges("finish fuel stop location capture")
      return
    }
    guard stop.metadataRequestID == requestID else { return }
    stop.latitude = location.coordinate.latitude
    stop.longitude = location.coordinate.longitude
    modelContext.saveChanges("save fuel stop coordinates")

    async let place = GeocodingService().fuelStopLocation(at: location)
    async let weather = try? WeatherFetchService().fetchWeather(at: location, type: .start)
    let (name, conditions) = await (place, weather)
    guard stop.metadataRequestID == requestID else { return }
    stop.placeName = name?.place
    stop.countryName = name?.country
    stop.temperatureCelsius = conditions?.temperatureCelsius
    stop.weatherCondition = conditions?.conditionDescription
    stop.metadataRequestID = nil
    modelContext.saveChanges("save fuel stop place and weather")
  }

  func resolveStoredLocations(for ids: [PersistentIdentifier]) async {
    for id in ids {
      guard !Task.isCancelled else { return }
      await resolveStoredLocation(for: id)
    }
  }

  func resolveStoredLocation(for id: PersistentIdentifier) async {
    let descriptor = FetchDescriptor<FuelStop>(predicate: #Predicate { $0.persistentModelID == id })
    guard let stop = try? modelContext.fetch(descriptor).first,
          !stop.isDeleted, stop.countryName == nil, stop.metadataRequestID == nil,
          let latitude = stop.latitude, let longitude = stop.longitude,
          CLLocationCoordinate2DIsValid(.init(latitude: latitude, longitude: longitude)),
          resolvingLocationIDs.insert(id).inserted else { return }
    defer { resolvingLocationIDs.remove(id) }

    let location = CLLocation(latitude: latitude, longitude: longitude)
    guard let result = await GeocodingService().fuelStopLocation(at: location),
          !Task.isCancelled, !stop.isDeleted, stop.countryName == nil, stop.metadataRequestID == nil,
          stop.latitude == latitude, stop.longitude == longitude else { return }
    stop.placeName = stop.placeName ?? result.place
    stop.countryName = result.country
    modelContext.saveChanges("save fuel stop country")
  }

  func monitorOdometer() async {
    while !Task.isCancelled {
      await fillPendingOdometer()
      try? await Task.sleep(for: .seconds(15))
    }
  }

  func requestOdometer(for stop: FuelStop) {
    guard let adapterID = adapter.savedAdapterID else { return }
    let descriptor = FetchDescriptor<FuelStop>(predicate: #Predicate {
      $0.odometerAdapterID == adapterID && $0.odometerRequestedAt != nil
    })
    for pending in (try? modelContext.fetch(descriptor)) ?? [] {
      pending.odometerRequestedAt = nil
      pending.odometerAdapterID = nil
    }
    if stop.odometerMetres == nil {
      stop.odometerRequestedAt = .now
      stop.odometerAdapterID = adapterID
    }
  }

  func fillPendingOdometer() async {
    guard let adapterID = adapter.savedAdapterID, !isReadingOdometer else { return }
    let cutoff = Date.now.addingTimeInterval(-2 * 60 * 60)
    var pending = FetchDescriptor<FuelStop>(
      predicate: #Predicate {
        $0.odometerAdapterID == adapterID && $0.odometerRequestedAt != nil && $0.odometerMetres == nil
      },
      sortBy: [SortDescriptor(\.odometerRequestedAt, order: .reverse)]
    )
    pending.fetchLimit = 1
    guard let stop = try? modelContext.fetch(pending).first,
          let requestedAt = stop.odometerRequestedAt, requestedAt >= cutoff else { return }
    isReadingOdometer = true
    defer { isReadingOdometer = false }
    guard let metres = await adapter.sampleOdometerMetres(at: .fuelStop), !Task.isCancelled,
          metres.isFinite, metres >= 0, adapter.savedAdapterID == adapterID,
          stop.odometerMetres == nil, stop.odometerRequestedAt == requestedAt else { return }
    stop.odometerMetres = metres
    stop.odometerRequestedAt = nil
    stop.odometerAdapterID = nil
    modelContext.saveChanges("save fuel stop odometer")
  }
}
