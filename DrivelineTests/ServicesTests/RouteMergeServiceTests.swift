//
//  RouteMergeServiceTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 17/06/2026.
//

@testable import Driveline
import Foundation
import SwiftData
import Testing

@MainActor
final class RouteMergeServiceTests: SwiftDataBaseTestCase {

  @Test
  func manualAndAutomaticMergesKeepMixedActivitiesSeparate() async throws {
    let (drive, walk) = try makeDrivePair()
    walk.category = .walk
    context?.saveChanges()

    let service = makeService()
    let manual = await service.merge(
      driveIDs: [drive.persistentModelID, walk.persistentModelID],
      mergedName: nil,
      onProgress: { _ in }
    )
    let automatic = await service.mergeDay(containing: drive.startedAt)

    #expect(manual == nil)
    #expect(automatic == nil)
    #expect(await service.mergeDay(containing: walk.startedAt, isWalk: true) == nil)
    #expect(try freshContext().fetchCount(FetchDescriptor<Drive>()) == 2)
  }

  @Test
  func mergingWalksPreservesTheirCategoryAndManualTrigger() async throws {
    let (first, second) = try makeDrivePair()
    first.category = .walk
    second.category = .walk
    context?.saveChanges()

    let result = try #require(await makeService().merge(
      driveIDs: [first.persistentModelID, second.persistentModelID],
      mergedName: "Combined Walk",
      onProgress: { _ in }
    ))
    let merged = try #require(freshContext().model(for: result.mergedID) as? Drive)
    #expect(merged.category == .walk)
    #expect(merged.trigger == .manual)
    #expect(merged.name == "Combined Walk")
  }

  // MARK: - merge name

  @Test
  func mergeCreatesNewDriveWithCorrectName() async throws {
    let (first, second) = try makeDrivePair()
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Long Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.name == "Long Trip")
  }

  // MARK: - merge dates

  @Test
  func mergeUsesFirstDriveStartedAt() async throws {
    let start = Date(timeIntervalSinceReferenceDate: 1000)
    let (first, second) = try makeDrivePair(firstStartedAt: start)
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.startedAt == start)
  }

  @Test
  func mergeUsesSecondDriveEndedAt() async throws {
    let end = Date(timeIntervalSinceReferenceDate: 5000)
    let (first, second) = try makeDrivePair(secondEndedAt: end)
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.endedAt == end)
  }

  @Test
  func mergeFallsBackToFirstEndedAtWhenSecondEndedAtIsNil() async throws {
    let end = Date(timeIntervalSinceReferenceDate: 3000)
    let (first, second) = try makeDrivePair(firstEndedAt: end, secondEndedAt: nil)
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.endedAt == end)
  }

  @Test
  func mergeKeepsLatestArrivalWhenDrivesOverlap() async throws {
    let latestEnd = Date(timeIntervalSinceReferenceDate: 5000)
    let (first, second) = try makeDrivePair(firstEndedAt: latestEnd)
    first.endPlaceName = "Destination"
    second.endPlaceName = "Shorter drive"
    first.startOdometerMetres = 54_292_400
    first.endOdometerMetres = 54_294_100
    first.endOdometerIsEstimated = true
    second.startOdometerMetres = 54_293_000
    second.endOdometerMetres = 54_293_600
    try context!.save()

    let result = await makeService().merge(
      driveIDs: [first.persistentModelID, second.persistentModelID],
      mergedName: nil,
      onProgress: { _ in }
    )

    #expect(result != nil)
    let fetchedDrive = try fetchMerged(excluding: [first.id, second.id])
    let merged = try #require(fetchedDrive)
    #expect(merged.endedAt == latestEnd)
    #expect(merged.endPlaceName == "Destination")
    #expect(merged.startOdometerMetres == 54_292_400)
    #expect(merged.endOdometerMetres == 54_294_100)
    #expect(merged.endOdometerIsEstimated == true)
  }

  // MARK: - merge status

  @Test
  func mergeSetsStatusToFinished() async throws {
    let (first, second) = try makeDrivePair()
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.status == .finished)
  }

  // MARK: - merge trigger

  @Test(arguments: [
    (Drive.RecordingTrigger.automatic, Drive.RecordingTrigger.manual),
    (Drive.RecordingTrigger.manual, Drive.RecordingTrigger.automatic),
    (Drive.RecordingTrigger.automatic, Drive.RecordingTrigger.automatic)
  ])
  func mergeSetsTriggerToAutomaticWhenEitherDriveIsAutomatic(
    firstTrigger: Drive.RecordingTrigger,
    secondTrigger: Drive.RecordingTrigger
  ) async throws {
    let (first, second) = try makeDrivePair()
    first.trigger = firstTrigger
    second.trigger = secondTrigger
    try context!.save()

    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })

    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.trigger == .automatic)
  }

  @Test
  func mergeKeepsTriggerManualWhenBothDrivesAreManual() async throws {
    let (first, second) = try makeDrivePair()

    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })

    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.trigger == .manual)
  }

  // MARK: - merge place names

  @Test
  func mergeUsesFirstDriveStartPlaceName() async throws {
    let (first, second) = try makeDrivePair()
    first.startPlaceName = "Home"
    second.startPlaceName = "Café"
    try context!.save()
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.startPlaceName == "Home")
  }

  @Test
  func mergeUsesSecondDriveEndPlaceName() async throws {
    let (first, second) = try makeDrivePair()
    first.endPlaceName = "Midpoint"
    second.endPlaceName = "Office"
    try context!.save()
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.endPlaceName == "Office")
  }

  // MARK: - merge positions

  @Test
  func mergeConcatenatesPositionsFromFirstThenSecond() async throws {
    let t1 = Date(timeIntervalSinceReferenceDate: 100)
    let t2 = Date(timeIntervalSinceReferenceDate: 200)
    let t3 = Date(timeIntervalSinceReferenceDate: 300)
    let t4 = Date(timeIntervalSinceReferenceDate: 400)

    let (first, second) = try makeDrivePair()
    first.positions = [makePosition(timestamp: t1), makePosition(timestamp: t2)]
    second.positions = [makePosition(timestamp: t3), makePosition(timestamp: t4)]
    try context!.save()

    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })

    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.orderedPositions.map(\.timestamp) == [t1, t2, t3, t4])
  }

  // MARK: - merge persistence

  @Test
  func mergeReducesDriveCountByOne() async throws {
    let (first, second) = try makeDrivePair()
    let beforeCount = try freshContext().fetchCount(FetchDescriptor<Drive>())
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let afterCount = try freshContext().fetchCount(FetchDescriptor<Drive>())
    #expect(afterCount == beforeCount - 1)
  }

  @Test
  func mergeDeletesOriginalDrives() async throws {
    let (first, second) = try makeDrivePair()
    let firstID = first.id
    let secondID = second.id
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let remaining = try freshContext().fetchCount(
      FetchDescriptor<Drive>(predicate: #Predicate { $0.id == firstID || $0.id == secondID })
    )
    #expect(remaining == 0)
  }

  @Test
  func mergeReturnsResultWithMergedAndDeletedIDs() async throws {
    let (first, second) = try makeDrivePair()
    let result = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(result?.mergedID == merged?.persistentModelID)
    #expect(Set(result?.deletedIDs ?? []) == Set([first.id, second.id]))
  }

  // MARK: - accumulated distance

  @Test
  func mergeComputesAccumulatedDistanceFromCombinedPositions() async throws {
    let t1 = Date(timeIntervalSinceReferenceDate: 100)
    let t2 = Date(timeIntervalSinceReferenceDate: 200)
    let t3 = Date(timeIntervalSinceReferenceDate: 300)
    let t4 = Date(timeIntervalSinceReferenceDate: 400)

    let (first, second) = try makeDrivePair()
    first.positions = [
      makePosition(timestamp: t1, latitude: 51.5000, longitude: -0.1000),
      makePosition(timestamp: t2, latitude: 51.5010, longitude: -0.1000)
    ]
    second.positions = [
      makePosition(timestamp: t3, latitude: 51.5020, longitude: -0.1000),
      makePosition(timestamp: t4, latitude: 51.5030, longitude: -0.1000)
    ]
    try context!.save()

    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })

    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect((merged?.accumulatedDistanceMetres ?? 0) > 0)
    #expect(merged?.accumulatedDistanceMetres == merged?.distanceMetres)
  }

  // MARK: - merge weather

  @Test
  func mergeKeepsStartWeatherFromFirstDrive() async throws {
    let (first, second) = try makeDrivePair()
    first.weatherReadings = [makeWeather(type: .start, temperature: 10)]
    second.weatherReadings = [makeWeather(type: .end, temperature: 20)]
    try context!.save()
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.startWeather?.temperatureCelsius == 10)
  }

  @Test
  func mergeKeepsEndWeatherFromSecondDrive() async throws {
    let (first, second) = try makeDrivePair()
    first.weatherReadings = [makeWeather(type: .start, temperature: 10)]
    second.weatherReadings = [makeWeather(type: .end, temperature: 20)]
    try context!.save()
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect(merged?.endWeather?.temperatureCelsius == 20)
  }

  @Test
  func mergeWeatherReadingsCountIsAtMostTwo() async throws {
    let (first, second) = try makeDrivePair()
    first.weatherReadings = [makeWeather(type: .start, temperature: 10)]
    second.weatherReadings = [makeWeather(type: .end, temperature: 20)]
    try context!.save()
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip", onProgress: { _ in })
    let merged = try fetchMerged(excluding: [first.id, second.id])
    #expect((merged?.weatherReadings?.count ?? 0) <= 2)
  }

  // MARK: - unresolvable IDs

  @Test
  func mergeReturnsNilAndChangesNothingWithFewerThanTwoDrives() async throws {
    let (first, _) = try makeDrivePair()
    let beforeCount = try freshContext().fetchCount(FetchDescriptor<Drive>())
    let result = await makeService().merge(
      driveIDs: [first.persistentModelID],
      mergedName: "Trip",
      onProgress: { _ in }
    )
    let afterCount = try freshContext().fetchCount(FetchDescriptor<Drive>())
    #expect(result == nil)
    #expect(afterCount == beforeCount)
  }

  // MARK: - progress

  @Test
  func mergeReportsMonotonicProgressEndingAtOne() async throws {
    let (first, second) = try makeDrivePair()
    let timestamps = (0..<600).map { Date(timeIntervalSinceReferenceDate: Double($0)) }
    first.positions = timestamps[0..<300].map { makePosition(timestamp: $0) }
    second.positions = timestamps[300..<600].map { makePosition(timestamp: $0) }
    try context!.save()

    let collector = ProgressCollector()
    _ = await makeService().merge(driveIDs: [first.persistentModelID, second.persistentModelID], mergedName: "Trip") { fraction in
      collector.append(fraction)
    }

    let values = collector.values
    #expect(!values.isEmpty)
    #expect(values.last == 1)
    #expect(values == values.sorted())
  }

  // MARK: - merge day

  @Test
  func mergeDayMergesAllFinishedDrivesInChronologicalOrder() async throws {
    let (first, second) = try makeDrivePair()
    let third = Drive(name: "Third")
    third.startedAt = Date(timeIntervalSinceReferenceDate: 5000)
    third.endedAt = Date(timeIntervalSinceReferenceDate: 6000)
    third.status = .finished
    context!.insert(third)
    try context!.save()

    let result = await makeService().mergeDay(containing: first.startedAt)

    let merged = result.flatMap { freshContext().model(for: $0.mergedID) as? Drive }
    #expect(merged?.startedAt == first.startedAt)
    #expect(merged?.endedAt == third.endedAt)
    #expect(result?.deletedIDs == [first.id, second.id, third.id])
  }

  @Test
  func mergeDayExcludesRecordingAndCrossMidnightDrives() async throws {
    let calendar = Calendar(identifier: .gregorian)
    let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 11)))
    let first = Drive(name: "First")
    first.startedAt = day.addingTimeInterval(100)
    first.endedAt = day.addingTimeInterval(200)
    first.status = .finished
    let second = Drive(name: "Second")
    second.startedAt = day.addingTimeInterval(300)
    second.endedAt = day.addingTimeInterval(400)
    second.status = .finished
    let recording = Drive(name: "Recording")
    recording.startedAt = day.addingTimeInterval(500)
    let crossMidnight = Drive(name: "Cross midnight")
    crossMidnight.startedAt = day.addingTimeInterval(23 * 60 * 60)
    crossMidnight.endedAt = day.addingTimeInterval(25 * 60 * 60)
    crossMidnight.status = .finished
    [first, second, recording, crossMidnight].forEach(context!.insert)
    try context!.save()

    let result = await makeService().mergeDay(containing: day, calendar: calendar)

    #expect(Set(result?.deletedIDs ?? []) == Set([first.id, second.id]))
    let remaining = try freshContext().fetch(FetchDescriptor<Drive>())
    #expect(remaining.contains { $0.id == recording.id })
    #expect(remaining.contains { $0.id == crossMidnight.id })
  }

  // MARK: - Helpers

  private func makeService() -> RouteMergeService {
    RouteMergeService(modelContainer: container!)
  }

  private func freshContext() -> ModelContext {
    ModelContext(container!)
  }

  private func makeDrivePair(
    firstStartedAt: Date = Date(timeIntervalSinceReferenceDate: 1000),
    firstEndedAt: Date? = Date(timeIntervalSinceReferenceDate: 2000),
    secondEndedAt: Date? = Date(timeIntervalSinceReferenceDate: 4000)
  ) throws -> (Drive, Drive) {
    let first = Drive(name: "First")
    first.startedAt = firstStartedAt
    first.endedAt = firstEndedAt
    first.status = .finished
    let second = Drive(name: "Second")
    second.startedAt = Date(timeIntervalSinceReferenceDate: 3000)
    second.endedAt = secondEndedAt
    second.status = .finished
    context!.insert(first)
    context!.insert(second)
    try context!.save()
    return (first, second)
  }

  private func makePosition(timestamp: Date, latitude: Double = 51.5, longitude: Double = -0.1) -> Position {
    Position(timestamp: timestamp, latitude: latitude, longitude: longitude,
             altitude: 10, horizontalAccuracy: 5, verticalAccuracy: 5,
             course: 0, courseAccuracy: 0, speed: 0, speedAccuracy: 0)
  }

  private func makeWeather(type: Weather.WeatherType, temperature: Double) -> Weather {
    Weather(temperatureCelsius: temperature, conditionDescription: "Clear", symbolName: "sun.max", type: type)
  }

  private func fetchMerged(excluding ids: [UUID]) throws -> Drive? {
    let all = try freshContext().fetch(FetchDescriptor<Drive>())
    return all.first { !ids.contains($0.id) }
  }
}

// MARK: - ProgressCollector

private final class ProgressCollector: @unchecked Sendable {

  // MARK: - Properties

  private let lock = NSLock()
  private var storage: [Double] = []

  // MARK: - Computed Properties

  var values: [Double] {
    lock.withLock { storage }
  }

  // MARK: - Actions

  func append(_ value: Double) {
    lock.withLock { storage.append(value) }
  }
}
