//
//  RouteRecordingServiceTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 30/05/2026.
//

@testable import Driveline
import Combine
import CoreLocation
import Foundation
import SwiftData
import Testing

@MainActor
final class RouteRecordingServiceTests: SwiftDataBaseTestCase {

  // MARK: - Odometer

  @Test
  func recordsOdometerOnlyAtDriveEndpoints() async throws {
    let odometer = TestOdometer(readings: [54_292_400, 54_294_100])
    let (service, locationService, _) = await makeServices(odometerService: odometer)
    service.startDrive()
    let route = try #require(service.drive)
    for _ in 0..<100 where route.startOdometerMetres == nil {
      await Task.yield()
    }
    #expect(route.startOdometerMetres == 54_292_400)
    locationService.locationPublisher.send(CLLocation(latitude: 53.37, longitude: -6.37))
    #expect(odometer.readCount == 1)
    route.accumulatedDistanceMetres = 2_500

    #expect(await service.finishDrive())
    #expect(route.endOdometerMetres == 54_294_100)
    #expect(route.endOdometerIsEstimated == false)
    #expect(odometer.readCount == 2)

    service.startWalk()
    let walk = try #require(service.drive)
    #expect(await service.finishWalk())
    #expect(walk.startOdometerMetres == nil)
    #expect(walk.endOdometerMetres == nil)
    #expect(odometer.readCount == 2)
  }

  @Test
  func startsArrivalOdometerReadBeforeStoppingGPS() async throws {
    let odometer = TestOdometer(readings: [54_292_400, 54_294_100])
    let (service, locationService, _) = await makeServices(odometerService: odometer)
    service.startDrive()
    let route = try #require(service.drive)
    for _ in 0..<100 where route.startOdometerMetres == nil {
      await Task.yield()
    }
    try #require(route.startOdometerMetres != nil)
    var locationWasRunningAtArrivalRead = false
    odometer.onRead = { endpoint in
      if endpoint == .arrival {
        locationWasRunningAtArrivalRead = locationService.status == .started
      }
    }

    #expect(await service.finishDrive())
    #expect(locationWasRunningAtArrivalRead)
    #expect(route.endOdometerMetres == 54_294_100)
  }

  @Test
  func resumedDriveReopensAdapterWithoutAnotherDepartureRead() async throws {
    let odometer = TestOdometer(readings: [54_294_100])
    let preferences = makePreferences(continueDriveIfRecentlyFinished: true)
    let (service, _, _) = await makeServices(userPreferences: preferences, odometerService: odometer)
    let drive = try insertFinishedDrive()
    drive.startOdometerMetres = 54_292_400
    drive.endOdometerMetres = 54_293_000
    drive.endOdometerIsEstimated = true

    service.startDrive(trigger: .automatic)

    #expect(service.drive === drive)
    #expect(odometer.prepareCount == 1)
    #expect(odometer.readCount == 0)
    #expect(drive.endOdometerMetres == nil)
    #expect(drive.endOdometerIsEstimated == nil)
    #expect(await service.finishDrive())
    #expect(drive.startOdometerMetres == 54_292_400)
    #expect(drive.endOdometerMetres == 54_294_100)
  }

  @Test
  func persistsEstimatedArrivalWhenAdapterDoesNotReply() async throws {
    let odometer = TestOdometer(readings: [54_292_400, nil])
    let (service, _, _) = await makeServices(odometerService: odometer)
    service.startDrive()
    let route = try #require(service.drive)
    for _ in 0..<100 where route.startOdometerMetres == nil {
      await Task.yield()
    }
    try #require(route.startOdometerMetres != nil)
    route.accumulatedDistanceMetres = 2_500

    #expect(await service.finishDrive())

    let routeID = route.id
    let freshContext = ModelContext(try #require(container))
    let descriptor = FetchDescriptor<Route>(predicate: #Predicate { $0.id == routeID })
    let persisted = try #require(try freshContext.fetch(descriptor).first)
    #expect(persisted.endOdometerMetres == 54_294_900)
    #expect(persisted.endOdometerIsEstimated == true)
  }

  @Test
  func leavesOdometerEmptyWhenAdapterDoesNotReply() async throws {
    let odometer = TestOdometer(readings: [nil])
    let (service, _, _) = await makeServices(odometerService: odometer)
    service.startDrive()
    let route = try #require(service.drive)
    #expect(await service.finishDrive())
    #expect(route.status == .finished)
    #expect(route.startOdometerMetres == nil)
    #expect(route.endOdometerMetres == nil)
  }

  // MARK: - startDrive

  @Test
  func startDriveCreatesRecordingDrive() async throws {
    let streamProvider = MockLocationStreamProvider()
    let (service, locationService, recorder) = await makeServices(streamProvider: streamProvider)
    defer { locationService.stop() }

    service.startDrive()

    #expect(service.drive != nil)
    #expect(locationService.status == .started)
    #expect(recorder.drive != nil)
    #expect(streamProvider.configuration == .automotiveNavigation)
  }

  @Test
  func startDriveSetsIsRecordingToTrue() async throws {
    let (service, _, _) = await makeServices()

    service.startDrive()

    #expect(service.isRecording == true)
  }

  @Test
  func duplicateStartKeepsRecordingAndFinishingTheSameDrive() async throws {
    let preferences = makePreferences(
      continueDriveIfRecentlyFinished: false,
      automaticallyMergeSameDayDrives: false
    )
    let (service, locationService, recorder) = await makeServices(userPreferences: preferences)

    service.startDrive(trigger: .automatic)
    let original = try #require(service.drive)
    service.startDrive(trigger: .automatic)
    locationService.locationPublisher.send(CLLocation(latitude: 53.37, longitude: -6.37))
    locationService.locationPublisher.send(CLLocation(latitude: 53.31, longitude: -6.45))

    #expect(service.drive === original)
    #expect(recorder.drive === original)
    #expect(await service.finishDrive())
    #expect(original.status == .finished)
    #expect(original.orderedPositions.count == 2)
    #expect(original.accumulatedDistanceMetres > 0)
    #expect(try count(where: #Predicate<Drive> { _ in true }) == 1)
  }

  @Test
  func walkFinishesManuallyAndIsNeverContinuedAsADrive() async throws {
    let preferences = makePreferences(
      continueDriveIfRecentlyFinished: true,
      automaticallyMergeSameDayDrives: true
    )
    let (service, _, _) = await makeServices(userPreferences: preferences)

    service.startWalk()
    let walk = try #require(service.drive)
    #expect(walk.isWalk)
    #expect(walk.trigger == .manual)

    service.startDrive(trigger: .automatic)
    await service.finishDrive()
    #expect(service.drive === walk)
    #expect(walk.status == .recording)

    #expect(await service.finishWalk())
    #expect(walk.status == .finished)
    #expect(walk.category == .walk)

    service.startDrive(trigger: .automatic)
    #expect(service.drive?.isWalk == false)
    #expect(service.drive?.id != walk.id)
  }

  @Test
  func finishingWalkUsesSameDayMergePreference() async throws {
    let preferences = makePreferences(
      continueDriveIfRecentlyFinished: false,
      automaticallyMergeSameDayDrives: true
    )
    let (service, _, _) = await makeServices(userPreferences: preferences)

    service.startWalk()
    #expect(await service.finishWalk())
    service.startWalk()
    #expect(await service.finishWalk())

    let freshContext = ModelContext(try #require(container))
    let walks = try freshContext.fetch(FetchDescriptor<Drive>())
    #expect(walks.count == 1)
    #expect(walks.first?.category == .walk)
  }

  // MARK: - finishDrive

  @Test
  func finishDriveStopsRecordingAndPersists() async throws {
    let (service, locationService, recorder) = await makeServices()

    service.startDrive()
    let startedDrive = service.drive!
    await service.finishDrive()

    #expect(locationService.status == .stopped)
    #expect(startedDrive.endedAt != nil)
    #expect(recorder.drive == nil)

    let persistedCount = try! count(where: #Predicate<Drive> { _ in true })
    #expect(persistedCount == 1)
  }

  @Test
  func finishDriveSetsIsRecordingToFalse() async throws {
    let (service, _, _) = await makeServices()

    service.startDrive()
    await service.finishDrive()

    #expect(service.isRecording == false)
  }

  @Test
  func finishDriveWithNoActiveDriveDoesNothing() async throws {
    let (service, _, _) = await makeServices()

    await service.finishDrive()

    #expect(service.drive == nil)
  }

  @Test
  func finishDriveWaitsForImmediateAutomaticMerge() async throws {
    try insertFinishedDrive()
    let preferences = makePreferences(
      continueDriveIfRecentlyFinished: false,
      automaticallyMergeSameDayDrives: true
    )
    let (service, _, _) = await makeServices(userPreferences: preferences)

    service.startDrive()
    await service.finishDrive()

    #expect(try count(where: #Predicate<Drive> { _ in true }) == 1)
  }

  @Test
  func startingNewDriveDoesNotCancelAutomaticMerge() async throws {
    try insertFinishedDrive()
    let preferences = makePreferences(
      continueDriveIfRecentlyFinished: false,
      automaticallyMergeSameDayDrives: true
    )
    let (service, _, _) = await makeServices(userPreferences: preferences)

    service.startDrive()
    await service.finishDrive()
    service.startDrive()

    _ = try await waitForDriveCount(2)
    #expect(service.isRecording)
  }

  @Test
  func finishDriveDefersMergeWhenRecentContinuationIsEnabled() async throws {
    try insertFinishedDrive()
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    defaults.set(true, forKey: "ContinueDriveIfRecentlyFinished")
    defaults.set(true, forKey: "AutomaticallyMergeSameDayDrives")
    let preferences = UserPreferences(defaults: defaults)
    let coordinator = await makeAutomaticMergeCoordinator(preferences: preferences)
    let (service, _, _) = await makeServices(
      automaticMergeCoordinator: coordinator,
      userPreferences: preferences
    )

    service.startDrive()
    await service.finishDrive()
    await Task.yield()

    #expect(try count(where: #Predicate<Drive> { _ in true }) == 2)
    #expect(preferences.pendingAutomaticMerge != nil)
  }

  @Test
  func resumingRecentDriveCancelsPendingAutomaticMerge() async throws {
    let finishedDrive = try insertFinishedDrive()
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    defaults.set(true, forKey: "ContinueDriveIfRecentlyFinished")
    defaults.set(true, forKey: "AutomaticallyMergeSameDayDrives")
    let preferences = UserPreferences(defaults: defaults)
    let coordinator = await makeAutomaticMergeCoordinator(preferences: preferences)
    await coordinator.requestMerge(containing: finishedDrive.startedAt, deferred: true)
    let (service, _, _) = await makeServices(
      automaticMergeCoordinator: coordinator,
      userPreferences: preferences
    )

    service.startDrive(trigger: .automatic)

    #expect(service.drive?.id == finishedDrive.id)
    #expect(preferences.pendingAutomaticMerge == nil)
  }

  // MARK: - initialDrive

  @Test
  func persistedWalkResumesAsWalk() async throws {
    let streamProvider = MockLocationStreamProvider()
    let (service, locationService, _) = await makeServices(streamProvider: streamProvider)
    service.startWalk()
    #expect(streamProvider.configuration == .fitness)
    locationService.stop()
    let started = try #require(service.drive)
    let freshContext = ModelContext(try #require(container))
    let restored = try #require(freshContext.model(for: started.persistentModelID) as? Drive)
    let restoredStreamProvider = MockLocationStreamProvider()
    let location = LocationService(streamProvider: restoredStreamProvider, sessionProvider: MockBackgroundActivitySessionProvider())
    let recorder = LocationDataRecorderService(locationService: location, modelContext: freshContext)
    let resumed = RouteRecordingService(
      modelContext: freshContext,
      locationService: location,
      locationDataRecorder: recorder,
      initialRoute: restored
    )

    #expect(resumed.isRecording)
    #expect(resumed.drive?.category == .walk)
    #expect(restoredStreamProvider.configuration == .fitness)
    #expect(await resumed.finishWalk())
  }

  @Test
  func initialDriveIsSetOnInit() async throws {
    let locationService = LocationService()
    let recorder = LocationDataRecorderService(locationService: locationService, modelContext: context!)
    let existingDrive = Drive(name: "Existing drive")
    let service = RouteRecordingService(modelContext: context!, locationService: locationService, locationDataRecorder: recorder, initialRoute: existingDrive)

    #expect(service.drive?.id == existingDrive.id)
  }

  @Test
  func initialDriveWithIsRecordingTrueSetsIsRecordingToTrue() async throws {
    let locationService = LocationService()
    let recorder = LocationDataRecorderService(locationService: locationService, modelContext: context!)
    let drive = Drive(name: "Test")
    drive.status = .recording
    let service = RouteRecordingService(modelContext: context!, locationService: locationService, locationDataRecorder: recorder, initialRoute: drive)

    #expect(service.isRecording == true)
  }

  @Test
  func initialRecordingDriveResumesLocationRecording() async throws {
    let locationService = LocationService()
    let recorder = LocationDataRecorderService(locationService: locationService, modelContext: context!)
    let drive = Drive(name: "Test")
    drive.status = .recording

    _ = RouteRecordingService(
      modelContext: context!,
      locationService: locationService,
      locationDataRecorder: recorder,
      initialRoute: drive
    )

    #expect(locationService.status == .started)
    #expect(recorder.drive?.id == drive.id)
  }

  @Test
  func initialDriveWithIsRecordingFalseSetsIsRecordingToFalse() async throws {
    let locationService = LocationService()
    let recorder = LocationDataRecorderService(locationService: locationService, modelContext: context!)
    let drive = Drive(name: "Test")
    drive.status = .finished
    let service = RouteRecordingService(modelContext: context!, locationService: locationService, locationDataRecorder: recorder, initialRoute: drive)

    #expect(service.isRecording == false)
    #expect(locationService.status == .stopped)
    #expect(recorder.drive == nil)
  }

  // MARK: - startDrive geocoding accuracy

  @Test
  func startDriveSetsStartPlaceNameFromAccurateLocation() async throws {
    let mockGeocoding = MockGeocodingService()
    let (service, locationService, _) = await makeServices(geocodingService: mockGeocoding)

    service.startDrive()

    let goodLocation = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    locationService.locationPublisher.send(goodLocation)

    await Task.yield()
    await Task.yield()

    #expect(service.drive?.startPlaceName == "Test Place")
  }

  @Test
  func startDriveGeocodesOnlyOnceEvenWithMultipleGoodLocations() async throws {
    let mockGeocoding = MockGeocodingService()
    let (service, locationService, _) = await makeServices(geocodingService: mockGeocoding)

    service.startDrive()

    let firstGood = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    let secondGood = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.502, longitude: -0.102),
      altitude: 0, horizontalAccuracy: 8, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )

    locationService.locationPublisher.send(firstGood)
    locationService.locationPublisher.send(secondGood)

    await Task.yield()
    await Task.yield()

    #expect(mockGeocoding.geocodedLocations.count == 1)
  }

  // MARK: - finishDrive classification

  @Test
  func finishDriveSetsDriveCategory() async throws {
    let mockClassifier = MockDriveClassifierService()
    let (service, _, _) = await makeServices(classifierService: mockClassifier)

    service.startDrive()
    let drive = service.drive!
    await service.finishDrive()

    let reloaded = try await reload(drive, until: { $0.category != .none })

    #expect(reloaded.category == mockClassifier.categoryToSet)
    #expect(reloaded.categoryModelVersion == Constants.Configuration.driveCategoryModelVersion)
  }

  // MARK: - finishDrive spotlight

  @Test
  func finishDriveIndexesDriveInSpotlight() async throws {
    let mockSpotlight = MockSpotlightIndex()
    let spotlightService = SpotlightIndexingService(index: mockSpotlight)
    let (service, _, _) = await makeServices(spotlightIndexingService: spotlightService)

    service.startDrive()
    await service.finishDrive()

    await Task.yield()
    await Task.yield()

    #expect(mockSpotlight.indexedItems.count == 1)
  }

  @Test
  func finishDriveWithNoActiveDriveDoesNotIndexSpotlight() async throws {
    let mockSpotlight = MockSpotlightIndex()
    let spotlightService = SpotlightIndexingService(index: mockSpotlight)
    let (service, _, _) = await makeServices(spotlightIndexingService: spotlightService)

    await service.finishDrive()

    await Task.yield()

    #expect(mockSpotlight.indexedItems.isEmpty)
  }

  // MARK: - finishDrive geocoding

  @Test
  func finishDriveTriggersSweepWhichSetsEndPlaceName() async throws {
    let mockGeocoding = MockGeocodingService()
    let (service, _, _) = await makeServices(geocodingService: mockGeocoding)

    service.startDrive()
    let drive = service.drive!
    let position = makePosition()
    context!.insert(position)
    drive.positions = [position]

    await service.finishDrive()

    let reloaded = try await reload(drive, until: { $0.endPlaceName != nil })

    #expect(reloaded.endPlaceName == "Test Place")
  }

  @Test
  func startDriveDoesNotOverwriteStartPlaceNameWhenGeocodingFails() async throws {
    let mockGeocoding = MockGeocodingService()
    mockGeocoding.result = nil
    let (service, locationService, _) = await makeServices(geocodingService: mockGeocoding)

    service.startDrive()
    let drive = service.drive!
    drive.startPlaceName = "Retry Result"

    let location = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    locationService.locationPublisher.send(location)

    await Task.yield()
    await Task.yield()

    #expect(drive.startPlaceName == "Retry Result")
  }

  // MARK: - resumeDrive geocoding

  @Test
  func resumeDriveSetsStartPlaceNameWhenPreviousGeocodingFailed() async throws {
    let mockGeocoding = MockGeocodingService()
    let finishedDrive = try insertFinishedDrive(startPlaceName: nil, endPlaceName: nil)
    let (service, locationService, _) = await makeServices(
      geocodingService: mockGeocoding,
      userPreferences: makePreferences(continueDriveIfRecentlyFinished: true)
    )

    service.startDrive(trigger: .automatic)

    let location = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    locationService.locationPublisher.send(location)

    await Task.yield()
    await Task.yield()

    #expect(finishedDrive.startPlaceName == "Test Place")
  }

  @Test
  func resumeDriveDoesNotReplaceExistingStartPlaceName() async throws {
    let mockGeocoding = MockGeocodingService()
    let finishedDrive = try insertFinishedDrive(startPlaceName: "Home", endPlaceName: nil)
    let (service, locationService, _) = await makeServices(
      geocodingService: mockGeocoding,
      userPreferences: makePreferences(continueDriveIfRecentlyFinished: true)
    )

    service.startDrive(trigger: .automatic)

    let location = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    locationService.locationPublisher.send(location)

    await Task.yield()
    await Task.yield()

    #expect(finishedDrive.startPlaceName == "Home")
    #expect(mockGeocoding.geocodedLocations.isEmpty)
  }

  // MARK: - resumeDrive weather

  @Test
  func resumeDriveDoesNotFetchStartWeatherWhenAlreadyPresent() async throws {
    let mockWeather = MockWeatherFetchService()
    let finishedDrive = try insertFinishedDrive()
    let existingWeather = Weather(temperatureCelsius: 20, conditionDescription: "Sunny", symbolName: "sun.max.fill", type: .start)
    context!.insert(existingWeather)
    finishedDrive.weatherReadings = [existingWeather]
    try context!.save()
    let (service, locationService, _) = await makeServices(
      weatherService: mockWeather,
      userPreferences: makePreferences(continueDriveIfRecentlyFinished: true)
    )

    service.startDrive(trigger: .automatic)

    let location = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    locationService.locationPublisher.send(location)

    await Task.yield()
    await Task.yield()

    #expect(mockWeather.fetchedLocations.isEmpty)
  }

  @Test
  func resumeDriveFetchesStartWeatherWhenMissing() async throws {
    let mockWeather = MockWeatherFetchService()
    let finishedDrive = try insertFinishedDrive()
    let (service, locationService, _) = await makeServices(
      weatherService: mockWeather,
      userPreferences: makePreferences(continueDriveIfRecentlyFinished: true)
    )

    service.startDrive(trigger: .automatic)

    let location = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    locationService.locationPublisher.send(location)

    await Task.yield()
    await Task.yield()

    #expect(finishedDrive.startWeather?.type == .start)
    #expect(mockWeather.fetchedLocations.count == 1)
  }

  // MARK: - Continue drive if recently finished

  @Test
  func startDriveWithToggleOnResumesRecentlyFinishedDrive() async throws {
    let finishedDrive = try insertFinishedDrive(startPlaceName: "Home", endPlaceName: "Work")
    let (service, locationService, _) = await makeServices(userPreferences: makePreferences(continueDriveIfRecentlyFinished: true))

    service.startDrive(trigger: .automatic)

    #expect(service.drive?.id == finishedDrive.id)
    #expect(service.drive?.status == .recording)
    #expect(service.drive?.endedAt == nil)
    #expect(service.drive?.endPlaceName == nil)
    #expect(service.drive?.startPlaceName == "Home")
    #expect(locationService.status == .started)
  }

  @Test
  func startDriveWithToggleOnCreatesNewDriveIfNoneRecentlyFinished() async throws {
    let (service, _, _) = await makeServices(userPreferences: makePreferences(continueDriveIfRecentlyFinished: true))

    service.startDrive(trigger: .automatic)

    #expect(service.drive != nil)
    let driveCount = try count(where: #Predicate<Drive> { _ in true })
    #expect(driveCount == 1)
  }

  @Test
  func startDriveWithToggleOnCreatesNewDriveIfFinishedDriveIsOlderThan30Minutes() async throws {
    let oldDrive = try insertFinishedDrive(endedAt: .now.addingTimeInterval(-3600))
    let (service, _, _) = await makeServices(userPreferences: makePreferences(continueDriveIfRecentlyFinished: true))

    service.startDrive(trigger: .automatic)

    #expect(service.drive?.id != oldDrive.id)
    let driveCount = try count(where: #Predicate<Drive> { _ in true })
    #expect(driveCount == 2)
  }

  @Test
  func startDriveWithManualTriggerAlwaysCreatesNewDrive() async throws {
    try insertFinishedDrive()
    let (service, _, _) = await makeServices(userPreferences: makePreferences(continueDriveIfRecentlyFinished: true))

    service.startDrive(trigger: .manual)

    let driveCount = try count(where: #Predicate<Drive> { _ in true })
    #expect(driveCount == 2)
  }

  @Test
  func startDriveWithToggleOffAlwaysCreatesNewDrive() async throws {
    try insertFinishedDrive()
    let (service, _, _) = await makeServices(userPreferences: makePreferences(continueDriveIfRecentlyFinished: false))

    service.startDrive(trigger: .automatic)

    let driveCount = try count(where: #Predicate<Drive> { _ in true })
    #expect(driveCount == 2)
  }

  // MARK: - startDrive weather

  @Test
  func startDriveFetchesStartWeatherFromFirstLocation() async throws {
    let mockWeather = MockWeatherFetchService()
    let (service, locationService, _) = await makeServices(weatherService: mockWeather)

    service.startDrive()

    let location = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    locationService.locationPublisher.send(location)

    await Task.yield()
    await Task.yield()

    #expect(service.drive?.startWeather?.conditionDescription == "Sunny")
    #expect(service.drive?.startWeather?.symbolName == "sun.max.fill")
    #expect(service.drive?.startWeather?.type == .start)
    #expect(mockWeather.fetchedLocations.count == 1)
  }

  @Test
  func startDriveFetchesWeatherOnlyOnceFromFirstLocation() async throws {
    let mockWeather = MockWeatherFetchService()
    let (service, locationService, _) = await makeServices(weatherService: mockWeather)

    service.startDrive()

    let first = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    let second = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.502, longitude: -0.102),
      altitude: 0, horizontalAccuracy: 8, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )

    locationService.locationPublisher.send(first)
    locationService.locationPublisher.send(second)

    await Task.yield()
    await Task.yield()

    #expect(mockWeather.fetchedLocations.count == 1)
  }

  @Test
  func startDriveDoesNotSetStartWeatherWhenFetchThrows() async throws {
    let mockWeather = MockWeatherFetchService()
    mockWeather.shouldThrow = true
    let (service, locationService, _) = await makeServices(weatherService: mockWeather)

    service.startDrive()

    let location = CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1),
      altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5,
      course: 0, courseAccuracy: 1, speed: 0, speedAccuracy: 0.5, timestamp: Date()
    )
    locationService.locationPublisher.send(location)

    await Task.yield()
    await Task.yield()

    #expect(service.drive?.startWeather == nil)
  }

  // MARK: - finishDrive task cancellation

  @Test
  func startDriveCancelsInFlightPlaceNameSweep() async throws {
    let mockGeocoding = MockGeocodingService()
    mockGeocoding.delay = .milliseconds(50)
    let (service, _, _) = await makeServices(geocodingService: mockGeocoding)

    let finishedDrive = try insertFinishedDrive()
    let position = makePosition()
    context!.insert(position)
    finishedDrive.positions = [position]
    try context!.save()

    await service.finishDrive()

    await Task.yield()
    await Task.yield()

    service.startDrive()

    try await Task.sleep(for: .milliseconds(100))

    #expect(finishedDrive.startPlaceName == nil)
  }

  // MARK: - finishDrive weather

  @Test
  func finishDriveFetchesEndWeatherFromLastPosition() async throws {
    let mockWeather = MockWeatherFetchService()
    let (service, _, _) = await makeServices(weatherService: mockWeather)

    service.startDrive()
    let drive = service.drive!
    let position = makePosition()
    context!.insert(position)
    drive.positions = [position]

    await service.finishDrive()

    await Task.yield()
    await Task.yield()

    #expect(drive.endWeather?.conditionDescription == "Sunny")
    #expect(drive.endWeather?.symbolName == "sun.max.fill")
    #expect(drive.endWeather?.type == .end)
  }

  @Test
  func finishDriveWithNoPositionsDoesNotFetchEndWeather() async throws {
    let mockWeather = MockWeatherFetchService()
    let (service, _, _) = await makeServices(weatherService: mockWeather)

    service.startDrive()
    await service.finishDrive()

    await Task.yield()
    await Task.yield()

    #expect(mockWeather.fetchedLocations.isEmpty)
  }

  // MARK: - Helpers

  private func makeServices(
    streamProvider: MockLocationStreamProvider = MockLocationStreamProvider(),
    geocodingService: (any GeocodingServiceProtocol)? = nil,
    weatherService: (any WeatherFetchServiceProtocol)? = nil,
    locationDataRecorder: (any LocationDataRecorderServiceProtocol)? = nil,
    spotlightIndexingService: SpotlightIndexingService? = nil,
    classifierService: (any DriveClassifierServiceProtocol)? = nil,
    automaticMergeCoordinator: AutomaticRouteMergeCoordinator? = nil,
    userPreferences: UserPreferences? = nil,
    odometerService: (any OdometerReadingService)? = nil
  ) async -> (RouteRecordingService, LocationService, any LocationDataRecorderServiceProtocol) {
    let mockGeo = geocodingService ?? MockGeocodingService()
    let mockWeather = weatherService ?? MockWeatherFetchService()
    let mockClassifier = classifierService ?? MockDriveClassifierService()
    let placeNameSweepService = PlaceNameSweepService(modelContainer: container!)
    await placeNameSweepService.configure(geocodingService: mockGeo)
    let categoryPredictionSweepService = CategoryPredictionSweepService(modelContainer: container!)
    await categoryPredictionSweepService.configure(classifierService: mockClassifier)
    let locationService = LocationService(streamProvider: streamProvider, sessionProvider: MockBackgroundActivitySessionProvider())
    let recorder = locationDataRecorder ?? LocationDataRecorderService(locationService: locationService, modelContext: context!)
    let service = RouteRecordingService(
      modelContext: context!,
      locationService: locationService,
      locationDataRecorder: recorder,
      geocodingService: mockGeo,
      weatherService: mockWeather,
      placeNameSweepService: placeNameSweepService,
      spotlightIndexingService: spotlightIndexingService,
      categoryPredictionSweepService: categoryPredictionSweepService,
      automaticMergeCoordinator: automaticMergeCoordinator,
      userPreferences: userPreferences ?? UserPreferences(),
      odometerService: odometerService
    )
    return (service, locationService, recorder)
  }

  private func makePosition(latitude: CLLocationDegrees = 51.5, longitude: CLLocationDegrees = -0.1) -> Position {
    Position(latitude: latitude, longitude: longitude, altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 5, course: 0, courseAccuracy: 0, speed: 0, speedAccuracy: 0)
  }

  @discardableResult
  private func insertFinishedDrive(endedAt: Date = .now, startPlaceName: String? = nil, endPlaceName: String? = nil) throws -> Drive {
    let drive = Drive(trigger: .automatic)
    drive.status = .finished
    drive.endedAt = endedAt
    drive.startPlaceName = startPlaceName
    drive.endPlaceName = endPlaceName
    context!.insert(drive)
    try context!.save()
    return drive
  }

  private func makePreferences(
    continueDriveIfRecentlyFinished: Bool,
    automaticallyMergeSameDayDrives: Bool = false
  ) -> UserPreferences {
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    defaults.set(continueDriveIfRecentlyFinished, forKey: "ContinueDriveIfRecentlyFinished")
    defaults.set(automaticallyMergeSameDayDrives, forKey: "AutomaticallyMergeSameDayDrives")
    return UserPreferences(defaults: defaults)
  }

  private func makeAutomaticMergeCoordinator(
    preferences: UserPreferences
  ) async -> AutomaticRouteMergeCoordinator {
    let categoryService = CategoryPredictionSweepService(modelContainer: container!)
    await categoryService.configure(classifierService: MockDriveClassifierService())
    return AutomaticRouteMergeCoordinator(
      modelContainer: container!,
      spotlightIndexingService: nil,
      categoryPredictionSweepService: categoryService,
      userPreferences: preferences
    )
  }

  private func waitForDriveCount(_ expectedCount: Int) async throws -> Int {
    for _ in 0..<100 {
      let freshContext = ModelContext(container!)
      let count = try freshContext.fetchCount(FetchDescriptor<Drive>())
      if count == expectedCount { return count }
      await Task.yield()
    }
    return try ModelContext(container!).fetchCount(FetchDescriptor<Drive>())
  }
}

@MainActor
private final class TestOdometer: OdometerReadingService {
  let hasSavedAdapter = true
  private(set) var readCount = 0
  var onRead: ((OdometerEndpoint) -> Void)?
  private(set) var prepareCount = 0
  private var readings: [Double?]

  init(readings: [Double?]) {
    self.readings = readings
  }

  func prepareForArrival() {
    prepareCount += 1
  }

  func sampleOdometerMetres(at endpoint: OdometerEndpoint) async -> Double? {
    guard !Task.isCancelled else { return nil }
    readCount += 1
    onRead?(endpoint)
    return readings.isEmpty ? nil : readings.removeFirst()
  }
}
