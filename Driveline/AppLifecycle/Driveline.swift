//
//  Driveline.swift
//  Driveline
//
//  Created by Damien Glancy on 30/05/2026.
//

import BackgroundTasks
import SwiftData
import SwiftUI

@main
struct Driveline: App {

  // MARK: - Properties

  @State private var locationService: LocationService
  @State private var driveService: RouteRecordingService
  @State private var placeNameSweepService: PlaceNameSweepService
  @State private var weatherSweepService: WeatherSweepService
  @State private var categoryPredictionSweepService: CategoryPredictionSweepService
  @State private var spotlightIndexingService: SpotlightIndexingService
  @State private var metricKitService: MetricKitService
  @State private var isOnboardingPresented: Bool
  @Environment(\.scenePhase) private var scenePhase

  private let fuelLogService: FuelLogService
  private let adapterState: AdapterState
  private let driveBinService: RouteBinService
  private let modelContainer: ModelContainer

  // MARK: - Computed Properties

  private var shouldMonitorFuelOdometer: Bool { scenePhase == .active || driveService.isRecording }

  private var sweepServices: [any SweepServiceProtocol] {
    [placeNameSweepService, weatherSweepService, categoryPredictionSweepService]
  }

  // MARK: - Lifecycle

  init() {
    let env = AppBootstrap.boot()
    let isOnboardingPresented = (!Driveline.isUITesting() || Driveline.isOnboardingTesting())
      && !UserPreferences().hasSeenWelcome
    self.modelContainer = env.modelContainer
    self.adapterState = env.adapterState
    self.fuelLogService = FuelLogService(
      modelContext: env.modelContainer.mainContext, locationService: env.locationService, adapter: env.adapterState
    )
    self.driveBinService = env.driveBinService
    _isOnboardingPresented = State(initialValue: isOnboardingPresented)
    _locationService = State(initialValue: env.locationService)
    _driveService = State(initialValue: env.driveService)
    _placeNameSweepService = State(initialValue: env.placeNameSweepService)
    _weatherSweepService = State(initialValue: env.weatherSweepService)
    _categoryPredictionSweepService = State(initialValue: env.categoryPredictionSweepService)
    _spotlightIndexingService = State(initialValue: env.spotlightIndexingService)
    _metricKitService = State(initialValue: env.metricKitService)
    RecordButtonTip.isOnboardingPresented = isOnboardingPresented
    StatsPanelTip.isOnboardingPresented = isOnboardingPresented
    EditDriveTip.isOnboardingPresented = isOnboardingPresented
  }

  // MARK: - Main View Scene

  var body: some Scene {
    WindowGroup {
      HomeView(isOnboardingPresented: isOnboardingPresented)
        .environment(locationService)
        .environment(driveService)
        .environment(adapterState)
        .environment(fuelLogService)
        .task(id: shouldMonitorFuelOdometer) {
          if shouldMonitorFuelOdometer { await fuelLogService.monitorOdometer() }
        }
        .environment(spotlightIndexingService)
        .environment(driveBinService)
        .sheet(isPresented: $isOnboardingPresented) {
          OnboardingWelcomeView {
            var prefs = UserPreferences()
            prefs.setHasSeenWelcome(true)
            isOnboardingPresented = false
          }
          .interactiveDismissDisabled()
        }
        .onChange(of: isOnboardingPresented, initial: true) { _, isPresented in
          RecordButtonTip.isOnboardingPresented = isPresented
          StatsPanelTip.isOnboardingPresented = isPresented
          EditDriveTip.isOnboardingPresented = isPresented
        }
        .onChange(of: scenePhase, initial: true) {
          switch scenePhase {
          case .active:
            if let inbox = FuelPhotoInbox.shared, !Self.isUITesting() {
              let preferences = UserPreferences()
              FuelPhotoInbox.defaultFuelKind = preferences.defaultFuelKind
              FuelPhotoInbox.octaneRatingMethods = preferences.octaneRatingMethods
              FuelPhotoInbox.defaultFuelOctane = preferences.defaultFuelOctane
              let context = modelContainer.mainContext
              let imported = FuelPhotoImporter.drain(inbox, into: context)
              Task {
                for id in imported {
                  await fuelLogService.resolveStoredLocation(for: id)
                  await FuelPhotoImporter.fillConversion(for: id, in: context)
                }
              }
            }
            Task {
              _ = await driveBinService.cleanUp()
              await driveBinService.scheduleCleanup()
            }
            sweepServices.forEach { service in Task { await service.sweep() } }
          case .background:
            Task { await driveBinService.scheduleCleanup() }
            sweepServices.forEach { scheduleSweepTask(for: $0) }
          default:
            break
          }
        }
    }
    .modelContainer(modelContainer)
  }

  // MARK: - Private

  private func scheduleSweepTask(for service: any SweepServiceProtocol) {
    let taskIdentifier = service.taskIdentifier
    let request = BGProcessingTaskRequest(identifier: taskIdentifier)
    request.requiresNetworkConnectivity = true
    BGTaskScheduler.shared.submitTaskRequest(request) { error in
      guard let error else { return }
      Log.lifecycle.error("Failed to schedule sweep task \(taskIdentifier): \(error.localizedDescription)")
    }
  }
}

// MARK: – Testing Extensions

extension Driveline {

  // MARK: - Actions

  static func isUITesting() -> Bool {
    ProcessInfo.processInfo.arguments.contains(Constants.Testing.UITestingFlag)
  }

  static func isTipTesting() -> Bool {
    ProcessInfo.processInfo.arguments.contains(Constants.Testing.TipTestingFlag)
  }

  static func isOnboardingTesting() -> Bool {
    ProcessInfo.processInfo.arguments.contains(Constants.Testing.OnboardingTestingFlag)
  }
}
