//
//  AppBootstrap.swift
//  Driveline
//
//  Created by Damien Glancy on 06/06/2026.
//

import BackgroundTasks
import Foundation
import SwiftData
import TipKit

@MainActor
enum AppBootstrap {

  // MARK: - Boot

  static func boot() -> AppEnvironment {
    Log.lifecycle.info("App starting")
    migrateUserPreferences()
    let modelContainer = createModelContainer(inMemoryOnly: Driveline.isUITesting())
    let locationService = setupLocationService()
    let locationDataRecorder = setupLocationDataRecorderService(
      locationService: locationService,
      modelContext: modelContainer.mainContext
    )
    let spotlightIndexingService = SpotlightIndexingService()
    let driveBinService = RouteBinService(modelContainer: modelContainer, spotlight: spotlightIndexingService)
    if !Driveline.isUITesting() {
      registerBinCleanup(driveBinService)
    }
    let placeNameSweepService = PlaceNameSweepService(modelContainer: modelContainer)
    Task { await placeNameSweepService.configure(spotlightIndexingService: spotlightIndexingService) }
    let weatherSweepService = WeatherSweepService(modelContainer: modelContainer)
    let categoryPredictionSweepService = CategoryPredictionSweepService(modelContainer: modelContainer)
    let automaticMergeCoordinator = AutomaticRouteMergeCoordinator(
      modelContainer: modelContainer,
      spotlightIndexingService: spotlightIndexingService,
      categoryPredictionSweepService: categoryPredictionSweepService
    )
    Task { await automaticMergeCoordinator.restorePendingMerge() }
    let activeDrive = findActiveDrive(in: modelContainer.mainContext)
    let adapterState = AdapterState()
    let driveService = RouteRecordingService(
      modelContext: modelContainer.mainContext,
      locationService: locationService,
      locationDataRecorder: locationDataRecorder,
      placeNameSweepService: placeNameSweepService,
      spotlightIndexingService: spotlightIndexingService,
      categoryPredictionSweepService: categoryPredictionSweepService,
      automaticMergeCoordinator: automaticMergeCoordinator,
      odometerService: Driveline.isUITesting() ? nil : adapterState,
      initialRoute: activeDrive
    )
    
    #if os(iOS)
    CarPlaySceneDelegate.driveServiceProvider = { driveService }
    #endif

    let metricKitService = MetricKitService()
    metricKitService.start()

    registerBGTasks([placeNameSweepService, weatherSweepService, categoryPredictionSweepService])
    registerIntentDependencies(driveService: driveService, modelContainer: modelContainer)

    if Driveline.isUITesting() { Log.lifecycle.info("Running in UI Testing mode") }
    configureTips(isUITesting: Driveline.isUITesting(), isTipTesting: Driveline.isTipTesting())
    configureOnboarding(isOnboardingTesting: Driveline.isOnboardingTesting())

    Log.lifecycle.info("App started")
    return AppEnvironment(modelContainer: modelContainer, locationService: locationService, adapterState: adapterState, driveService: driveService, placeNameSweepService: placeNameSweepService, weatherSweepService: weatherSweepService, categoryPredictionSweepService: categoryPredictionSweepService, spotlightIndexingService: spotlightIndexingService, driveBinService: driveBinService, metricKitService: metricKitService)
  }

  // MARK: - Private

  private static func migrateUserPreferences() {
    UserPreferences().removeLegacyActivityType()
  }

  private static func configureOnboarding(isOnboardingTesting: Bool) {
    guard isOnboardingTesting else { return }
    var prefs = UserPreferences()
    prefs.setHasCompletedOnboarding(false)
    prefs.setHasSeenWelcome(false)
    prefs.setHasSeenAutomationSetup(false)
  }

  private static func configureTips(isUITesting: Bool, isTipTesting: Bool) {
    guard !isUITesting || isTipTesting else { return }
    if isTipTesting { try? Tips.resetDatastore() }
    try? Tips.configure()
  }

  private static func createModelContainer(inMemoryOnly: Bool) -> ModelContainer {
    Log.lifecycle.info("Setting up data model and container")
    let schema = Schema([
      Drive.self,
      Position.self,
      Weather.self,
      FuelStop.self
    ])
    let modelConfiguration = ModelConfiguration(
      schema: schema,
      isStoredInMemoryOnly: inMemoryOnly,
      groupContainer: .none,
      cloudKitDatabase: inMemoryOnly ? .none : .automatic
    )
    do {
      return try ModelContainer(for: schema, configurations: [modelConfiguration])
    } catch {
      fatalError("Could not create ModelContainer: \(error)")
    }
  }

  private static func setupLocationService() -> LocationService {
    Log.lifecycle.info("Setting up location services")
    return LocationService()
  }

  private static func setupLocationDataRecorderService(
    locationService: LocationService,
    modelContext: ModelContext
  ) -> LocationDataRecorderService {
    Log.lifecycle.info("Setting up location data recorder")
    return LocationDataRecorderService(locationService: locationService, modelContext: modelContext)
  }

  private static func findActiveDrive(in modelContext: ModelContext) -> Route? {
    Log.lifecycle.info("Finding active drive")
    var descriptor = FetchDescriptor<Route>(predicate: #Predicate { $0.deletedAt == nil }, sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
    descriptor.fetchLimit = 1
    return (try? modelContext.fetch(descriptor))?.first.flatMap { $0.status != .finished ? $0 : nil }
  }

  nonisolated private static func registerBinCleanup(_ service: RouteBinService) {
    BGTaskScheduler.shared.register(forTaskWithIdentifier: RouteDeletion.taskIdentifier, using: nil) { task in
      let cleanup = Task {
        let success = await service.cleanUp()
        await service.scheduleCleanup()
        task.setTaskCompleted(success: success && !Task.isCancelled)
      }
      task.expirationHandler = { cleanup.cancel() }
    }
  }

  nonisolated private static func registerBGTasks(_ services: [any SweepServiceProtocol]) {
    services.forEach { registerBGTask($0) }
  }

  nonisolated private static func registerBGTask(_ service: any SweepServiceProtocol) {
    BGTaskScheduler.shared.register(forTaskWithIdentifier: service.taskIdentifier, using: nil) { task in
      guard let processingTask = task as? BGProcessingTask else {
        task.setTaskCompleted(success: false)
        return
      }
      let sweepTask = Task { @MainActor in
        await service.sweep()
        guard !Task.isCancelled else { return }
        processingTask.setTaskCompleted(success: true)
      }
      processingTask.expirationHandler = {
        sweepTask.cancel()
        processingTask.setTaskCompleted(success: false)
      }
    }
  }

  private static func registerIntentDependencies(
    driveService: RouteRecordingService,
    modelContainer: ModelContainer
  ) {
    Log.lifecycle.info("Registering dependencies for App Intents")
    IntentDependencyResolver.provider = { driveService }
    IntentDependencyResolver.modelContextProvider = { modelContainer.mainContext }
  }
}

// BGTask.setTaskCompleted(success:) is documented thread-safe; Sendable allows crossing actor boundaries.
extension BGTask: @retroactive @unchecked Sendable {}
