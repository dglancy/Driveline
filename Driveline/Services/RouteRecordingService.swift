//
//  RouteRecordingService.swift
//  Driveline
//
//  Created by Damien Glancy on 30/05/2026.
//

import CoreLocation
import Foundation
import Observation
import SwiftData
import Combine

@MainActor
@Observable
final class RouteRecordingService {

  // MARK: - Properties

  private(set) var drive: Route?

  var isRecording: Bool { drive?.status == .recording }

  private(set) var isFinishing = false
  @ObservationIgnored private let odometerService: (any OdometerReadingService)?
  @ObservationIgnored private var startOdometerTask: Task<Void, Never>?

  @ObservationIgnored private let modelContext: ModelContext
  @ObservationIgnored private let locationService: LocationService
  @ObservationIgnored private let locationDataRecorder: any LocationDataRecorderServiceProtocol
  @ObservationIgnored private let geocodingService: any GeocodingServiceProtocol
  @ObservationIgnored private let weatherService: any WeatherFetchServiceProtocol
  @ObservationIgnored private let placeNameSweepService: PlaceNameSweepService
  @ObservationIgnored private let spotlightIndexingService: SpotlightIndexingService?
  @ObservationIgnored private let categoryPredictionSweepService: CategoryPredictionSweepService
  @ObservationIgnored private let automaticMergeCoordinator: AutomaticRouteMergeCoordinator
  @ObservationIgnored private var userPreferences: UserPreferences
  @ObservationIgnored private var liveActivityCancellable: AnyCancellable?
  @ObservationIgnored private var startGeocodeCancellable: AnyCancellable?
  @ObservationIgnored private var startWeatherCancellable: AnyCancellable?
  @ObservationIgnored private var finishTasks: [Task<Void, Never>] = []
  #if os(iOS)
  @ObservationIgnored private let activityService = RouteActivityService()
  #endif

  // MARK: - Lifecycle

  init(modelContext: ModelContext,
       locationService: LocationService,
       locationDataRecorder: any LocationDataRecorderServiceProtocol,
       geocodingService: any GeocodingServiceProtocol = GeocodingService(),
       weatherService: any WeatherFetchServiceProtocol = WeatherFetchService(),
       placeNameSweepService: PlaceNameSweepService? = nil,
       spotlightIndexingService: SpotlightIndexingService? = nil,
       categoryPredictionSweepService: CategoryPredictionSweepService? = nil,
       automaticMergeCoordinator: AutomaticRouteMergeCoordinator? = nil,
       userPreferences: UserPreferences = UserPreferences(),
       odometerService: (any OdometerReadingService)? = nil,
       initialRoute: Route? = nil) {
    self.modelContext = modelContext
    self.locationService = locationService
    self.locationDataRecorder = locationDataRecorder
    self.geocodingService = geocodingService
    self.weatherService = weatherService
    self.placeNameSweepService = placeNameSweepService ?? PlaceNameSweepService(modelContainer: modelContext.container)
    self.spotlightIndexingService = spotlightIndexingService
    let categoryPredictionSweepService = categoryPredictionSweepService ?? CategoryPredictionSweepService(modelContainer: modelContext.container)
    self.categoryPredictionSweepService = categoryPredictionSweepService
    self.automaticMergeCoordinator = automaticMergeCoordinator ?? AutomaticRouteMergeCoordinator(
      modelContainer: modelContext.container,
      spotlightIndexingService: spotlightIndexingService,
      categoryPredictionSweepService: categoryPredictionSweepService,
      userPreferences: userPreferences
    )
    self.userPreferences = userPreferences
    self.odometerService = odometerService
    self.drive = initialRoute

    #if os(iOS)
    if initialRoute?.status != .recording {
      Task { await activityService.endAllActivities() }
    }
    #endif

    if let initialRoute, initialRoute.status == .recording {
      locationDataRecorder.startRecording(with: initialRoute)
      beginTracking(initialRoute)
      if !initialRoute.isWalk { odometerService?.prepareForArrival() }
    }
  }

  // MARK: - Actions

  func startDrive(trigger: Route.RecordingTrigger = .manual) {
    guard !isRecording, !isFinishing else { return }
    cancelFinishTasks()

    if trigger == .automatic && userPreferences.continueDriveIfRecentlyFinished,
       let recentDrive = findRecentlyFinishedDrive() {
      automaticMergeCoordinator.cancelPendingMerge(containing: recentDrive.startedAt)
      resumeDrive(recentDrive)
    } else {
      createNewDrive(trigger: trigger)
    }
  }
  
  func startWalk() {
    guard !isRecording, !isFinishing else { return }
    cancelFinishTasks()
    createNewDrive(trigger: .manual, category: .walk)
  }

  @discardableResult
  func finishDrive() async -> Bool {
    guard isRecording, !isFinishing, drive?.isWalk == false else { return true }
    return await finishRecording()
  }

  @discardableResult
  func finishWalk() async -> Bool {
    guard isRecording, !isFinishing, drive?.isWalk == true else { return true }
    return await finishRecording()
  }

  private func finishRecording() async -> Bool {
    isFinishing = true
    defer { isFinishing = false }
    let finishedAt = Date()
    let arrivalOdometerTask = beginArrivalOdometerRead()
    liveActivityCancellable = nil
    startGeocodeCancellable = nil
    startWeatherCancellable = nil
    locationService.stop()

    var finishedDriveDate: Date?
    var savedSuccessfully = true
    if let drive {
      drive.endedAt = finishedAt
      drive.status = .finished
      finishedDriveDate = drive.startedAt
      locationDataRecorder.stopRecording()
      drive.storeEndOdometerEstimateIfNeeded()
      savedSuccessfully = modelContext.saveChanges("finishing drive")
      if let metres = await arrivalOdometerTask?.value {
        drive.endOdometerMetres = metres
        drive.endOdometerIsEstimated = false
        modelContext.saveChanges("saving arrival odometer")
      }
      fetchEndWeather(for: drive)
      finishTasks.append(Task { await spotlightIndexingService?.indexDrive(drive) })
      if !drive.isWalk {
        let driveID = drive.persistentModelID
        finishTasks.append(Task { await categoryPredictionSweepService.classify(driveID: driveID) })
      }
    }

    self.drive = nil

    finishTasks.append(Task { await placeNameSweepService.sweep() })
    if savedSuccessfully,
       userPreferences.automaticallyMergeSameDayDrives,
       let finishedDriveDate {
      await automaticMergeCoordinator.requestMerge(
        containing: finishedDriveDate,
        deferred: userPreferences.continueDriveIfRecentlyFinished
      )
    }

    #if os(iOS)
    finishTasks.append(Task { await activityService.endActivity() })
    #endif
    return savedSuccessfully
  }

  // MARK: - Private functions

  private func beginArrivalOdometerRead() -> Task<Double?, Never>? {
    let departureOdometerTask = startOdometerTask
    departureOdometerTask?.cancel()
    guard drive?.isWalk == false, let odometerService, odometerService.hasSavedAdapter else { return nil }

    return Task.immediate { @MainActor in
      if let departureOdometerTask { await departureOdometerTask.value }
      return await odometerService.sampleOdometerMetres(at: .arrival)
    }
  }

  private func cancelFinishTasks() {
    finishTasks.forEach { $0.cancel() }
    finishTasks.removeAll()
  }

  private func createNewDrive(trigger: Route.RecordingTrigger, category: Route.Category = .none) {
    let drive = Route(trigger: trigger)
    drive.category = category
    self.drive = drive
    locationDataRecorder.startRecording(with: drive)
    beginTracking(drive)
    if !drive.isWalk, let odometerService, odometerService.hasSavedAdapter {
      let routeID = drive.id
      startOdometerTask = Task { [weak self] in
        guard let self else { return }
        defer { self.startOdometerTask = nil }
        guard !Task.isCancelled, let metres = await odometerService.sampleOdometerMetres(at: .departure),
              !Task.isCancelled, self.drive?.id == routeID else { return }
        self.drive?.startOdometerMetres = metres
        self.modelContext.saveChanges("saving departure odometer")
      }
    }
  }

  private func resumeDrive(_ route: Route) {
    route.status = .recording
    route.endedAt = nil
    route.endPlaceName = nil
    route.endOdometerMetres = nil
    route.endOdometerIsEstimated = nil
    self.drive = route
    modelContext.saveChanges()
    locationDataRecorder.startRecording(with: route)
    beginTracking(route)
    odometerService?.prepareForArrival()
  }

  private func beginTracking(_ route: Route) {
    locationService.start(configuration: route.isWalk ? .fitness : .automotiveNavigation)

    liveActivityCancellable = locationService.locationPublisher
      .sink { [weak self] _ in
        self?.updateLiveActivity()
      }

    setupStartPlaceNameGeocoding(for: route)
    setupStartWeather(for: route)

    #if os(iOS)
    activityService.startActivity(for: route)
    #endif
  }

  private func setupStartPlaceNameGeocoding(for route: Route) {
    guard route.startPlaceName == nil else { return }
    startGeocodeCancellable = locationService.locationPublisher
      .first()
      .sink { [weak self] location in
        Task { [weak self] in
          guard let self, let route = self.drive else { return }
          if let placeName = await self.geocodingService.reverseGeocode(location: location) {
            route.startPlaceName = placeName
            self.modelContext.saveChanges()
            self.updateLiveActivity()
          }
        }
      }
  }

  private func findRecentlyFinishedDrive() -> Route? {
    let cutoff = Date().addingTimeInterval(-Constants.Configuration.recentDriveInterval)
    let noEndDate = Date.distantPast
    let descriptor = FetchDescriptor<Route>(
      predicate: #Predicate { $0.deletedAt == nil && ($0.endedAt ?? noEndDate) >= cutoff },
      sortBy: [SortDescriptor(\Route.endedAt, order: .reverse)]
    )
    guard let drives = try? modelContext.fetch(descriptor) else { return nil }
    return drives.first { !$0.isWalk && $0.status == .finished }
  }

  private func updateLiveActivity() {
    #if os(iOS)
    guard let drive else { return }
    let elapsed = drive.activeDurationSeconds
    let avgSpeed = elapsed > 0 ? drive.accumulatedDistanceMetres / elapsed : 0
    let placeName = drive.startPlaceName
    let distance = drive.accumulatedDistanceMetres
    Task {
      await activityService.updateActivity(
        startPlaceName: placeName,
        distanceMetres: distance,
        avgSpeedMetresPerSecond: avgSpeed
      )
    }
    #endif
  }

  private func setupStartWeather(for route: Route) {
    guard route.weatherReadings?.contains(where: { $0.type == .start }) != true else { return }
    startWeatherCancellable = locationService.locationPublisher
      .first()
      .sink { [weak self] location in
        Task { [weak self] in
          guard let self, let route = self.drive else { return }
          do {
            let weather = try await self.weatherService.fetchWeather(at: location, type: .start)
            route.weatherReadings = (route.weatherReadings ?? []) + [weather]
            self.modelContext.saveChanges()
            Log.data.info("Start weather fetched: \(weather.conditionDescription), \(weather.temperatureCelsius)°C")
          } catch {
            Log.data.error("Start weather fetch failed: \(error)")
          }
        }
      }
  }

  private func fetchEndWeather(for route: Route) {
    guard let lastPosition = route.orderedPositions.last else { return }
    let location = CLLocation(latitude: lastPosition.latitude, longitude: lastPosition.longitude)
    finishTasks.append(Task { [weak self] in
      guard let self else { return }
      do {
        let weather = try await self.weatherService.fetchWeather(at: location, type: .end)
        route.weatherReadings = (route.weatherReadings ?? []) + [weather]
        self.modelContext.saveChanges()
        Log.data.info("End weather fetched: \(weather.conditionDescription), \(weather.temperatureCelsius)°C")
      } catch {
        Log.data.error("End weather fetch failed: \(error)")
      }
    })
  }
}
