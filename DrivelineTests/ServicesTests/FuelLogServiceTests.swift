//
//  FuelLogServiceTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation
import SwiftData
import Testing
@testable import Driveline

@MainActor
struct FuelLogServiceTests {

  @Test func retriesUnavailableReadingAndPersistsTheNextSuccess() async throws {
    let container = try makeContainer()
    let context = container.mainContext
    let adapter = FuelOdometerStub()
    let service = FuelLogService(modelContext: context, locationService: LocationService(), adapter: adapter)
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    context.insert(stop)
    service.requestOdometer(for: stop)
    #expect(context.saveChanges())

    await service.fillPendingOdometer()
    #expect(stop.odometerMetres == nil)
    #expect(stop.odometerRequestedAt != nil)

    adapter.metres = 42_500_000
    let reopenedService = FuelLogService(modelContext: context, locationService: LocationService(), adapter: adapter)
    await reopenedService.fillPendingOdometer()
    let persisted = try #require(ModelContext(container).fetch(FetchDescriptor<FuelStop>()).first)
    #expect(persisted.odometerMetres == 42_500_000)
    #expect(persisted.odometerRequestedAt == nil)
  }

  @Test func latestStopSupersedesPendingReadingAndManualReadingTakesPriority() async throws {
    let container = try makeContainer()
    let context = container.mainContext
    let adapter = FuelOdometerStub()
    let service = FuelLogService(modelContext: context, locationService: LocationService(), adapter: adapter)
    let previous = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    let latest = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    context.insert(previous)
    service.requestOdometer(for: previous)
    latest.odometerMetres = 42_500_000
    context.insert(latest)
    service.requestOdometer(for: latest)
    #expect(context.saveChanges())

    adapter.metres = 42_600_000
    await service.fillPendingOdometer()
    #expect(previous.odometerRequestedAt == nil)
    #expect(previous.odometerMetres == nil)
    #expect(latest.odometerMetres == 42_500_000)
    #expect(adapter.calls == 0)
  }

  @Test func expiredReadingIsIgnored() async throws {
    let container = try makeContainer()
    let context = container.mainContext
    let adapter = FuelOdometerStub()
    let service = FuelLogService(modelContext: context, locationService: LocationService(), adapter: adapter)
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    stop.odometerRequestedAt = .now.addingTimeInterval(-3 * 60 * 60)
    stop.odometerAdapterID = adapter.savedAdapterID
    context.insert(stop)
    #expect(context.saveChanges())

    await service.fillPendingOdometer()
    #expect(adapter.calls == 0)
  }

  @Test func pendingStopCannotBeFilledByAnotherAdapter() async throws {
    let container = try makeContainer()
    let context = container.mainContext
    let adapter = FuelOdometerStub()
    let service = FuelLogService(modelContext: context, locationService: LocationService(), adapter: adapter)
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    context.insert(stop)
    service.requestOdometer(for: stop)
    #expect(context.saveChanges())

    adapter.savedAdapterID = UUID()
    adapter.metres = 42_500_000
    await service.fillPendingOdometer()
    #expect(stop.odometerMetres == nil)
    #expect(adapter.calls == 0)
  }

  private func makeContainer() throws -> ModelContainer {
    try ModelContainer(for: FuelStop.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
  }
}

@MainActor
private final class FuelOdometerStub: OdometerReadingService {
  let hasSavedAdapter = true
  var savedAdapterID: UUID? = UUID()
  var metres: Double?
  private(set) var calls = 0

  func sampleOdometerMetres(at endpoint: OdometerEndpoint) async -> Double? {
    #expect(endpoint == .fuelStop)
    calls += 1
    return metres
  }
}
