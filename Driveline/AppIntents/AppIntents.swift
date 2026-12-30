//
//  AppIntents.swift
//  Driveline
//
//  Created by Damien Glancy on 30/05/2026.
//

import AppIntents
import SwiftData
import UniformTypeIdentifiers

// MARK: - Intent Dependency Resolver

enum IntentDependencyResolver {

  // MARK: - Properties

  static var provider: (() -> RouteRecordingService?)?
  static var modelContextProvider: (() -> ModelContext?)?
}

// MARK: - App Intent Shortcuts

struct DrivelineShortcuts: AppShortcutsProvider {

  // MARK: - Computed Properties

  @AppShortcutsBuilder
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: StartDriveIntent(),
      phrases: [
        "Start recording a drive with \(.applicationName)",
        "Start a drive in \(.applicationName)",
        "Start my drive in \(.applicationName)"
      ],
      shortTitle: "Start Route",
      systemImageName: "record.circle"
    )

    AppShortcut(
      intent: FinishDriveIntent(),
      phrases: [
        "Finish recording a drive with \(.applicationName)",
        "Finish a drive in \(.applicationName)",
        "Finish my drive in \(.applicationName)"
      ],
      shortTitle: "Finish Route",
      systemImageName: "stop.circle"
    )

    AppShortcut(
      intent: ExportLatestDriveGPXIntent(),
      phrases: [
        "Export my latest drive with \(.applicationName)",
        "Export my latest drive as GPX with \(.applicationName)",
        "Get my latest drive GPX file with \(.applicationName)"
      ],
      shortTitle: "Export Route GPX",
      systemImageName: "square.and.arrow.up"
    )
  }
}

// MARK: - Start Drive Intent

// Saved shortcuts resolve these existing actions by intent type name.

struct StartDriveIntent: AppIntent {

  // MARK: - Properties

  static var title: LocalizedStringResource { "Start Route" }
  static let description = IntentDescription("Start recording a drive or walk.", categoryName: "Route")

  @Parameter(title: "Route Type", default: .drive)
  var routeType: RouteActivityType?

  static var parameterSummary: some ParameterSummary {
    Summary("Start Route (\(\.$routeType))")
  }

  // MARK: - Actions

  func perform() async throws -> some IntentResult {
    Log.lifecycle.info("Running perform on StartDriveIntent intent")

    let service = try await resolveRouteRecordingService()
    switch routeType ?? .drive {
    case .drive: await service.startDrive(trigger: .automatic)
    case .walk: await service.startWalk()
    }
    return .result()
  }
}

// MARK: - Finish Drive Intent

struct FinishDriveIntent: LiveActivityIntent {

  // MARK: - Properties

  static var title: LocalizedStringResource { "Finish Route" }
  static let description = IntentDescription("Finish recording a drive or walk.", categoryName: "Route")

  @Parameter(title: "Route Type", default: .drive)
  var routeType: RouteActivityType?

  static var parameterSummary: some ParameterSummary {
    Summary("Finish Route (\(\.$routeType))")
  }

  // MARK: - Actions

  func perform() async throws -> some IntentResult {
    Log.lifecycle.info("Running perform on FinishDriveIntent intent")

    let service = try await resolveRouteRecordingService()
    let saved = switch routeType ?? .drive {
    case .drive: await service.finishDrive()
    case .walk: await service.finishWalk()
    }
    guard saved else { throw FinishRouteError.saveFailed }
    return .result()
  }
}

struct FinishWalkIntent: LiveActivityIntent {

  // MARK: - Properties

  static var title: LocalizedStringResource { "Finish walk" }
  static let isDiscoverable = false
  static let description: IntentDescription = .init("Finish recording a walk.", categoryName: "Drive")

  // MARK: - Actions

  func perform() async throws -> some IntentResult {
    Log.lifecycle.info("Running perform on FinishWalkIntent intent")

    let driveService = try await resolveRouteRecordingService()
    if await driveService.isRecording {
      guard await driveService.finishWalk() else {
        throw FinishRouteError.saveFailed
      }
    }
    return .result()
  }
}

// MARK: - Export Latest Drive GPX Intent

struct ExportLatestDriveGPXIntent: AppIntent {

  // MARK: - Properties

  static var title: LocalizedStringResource { "Export Route GPX" }
  static let description: IntentDescription = .init(
    "Creates a GPX file for the most recently finished route. Add a Save File, Share, or upload action afterward to use the file.",
    categoryName: "Route"
  )
  static var supportedModes: IntentModes { .background }
  static var allowedExecutionTargets: IntentExecutionTargets { .main }

  // MARK: - Actions

  @MainActor
  func perform() async throws -> some ReturnsValue<IntentFile> {
    Log.lifecycle.info("Running perform on ExportLatestDriveGPXIntent intent")

    let modelContext = try resolveModelContext()
    do {
      let fileURL = try await LatestRouteGPXExporter(modelContext: modelContext).export()
      var file = IntentFile(fileURL: fileURL, filename: fileURL.lastPathComponent, type: .xml)
      file.removedOnCompletion = true
      return .result(value: file)
    } catch let error as LatestDriveGPXExportError {
      throw error
    } catch ExportError.emptyDrive {
      throw LatestDriveGPXExportError.noCoordinates
    } catch {
      Log.data.error("Failed to export latest drive as GPX: \(error.localizedDescription)")
      throw LatestDriveGPXExportError.exportFailed
    }
  }
}

// MARK: - Latest Drive GPX Exporter

@MainActor
struct LatestRouteGPXExporter {

  // MARK: - Properties

  let modelContext: ModelContext

  // MARK: - Actions

  func export() async throws -> URL {
    let descriptor = FetchDescriptor<Route>(
      predicate: #Predicate { $0.deletedAt == nil },
      sortBy: [SortDescriptor(\Route.endedAt, order: .reverse)]
    )
    let drives = try modelContext.fetch(descriptor)
    guard let drive = drives.first(where: { $0.status == .finished }) else {
      throw LatestDriveGPXExportError.noFinishedDrive
    }
    return try await ExportRouteGPX().export(route: drive)
  }
}

// MARK: - Error enums

enum AppIntentDependencyError: Error, CustomLocalizedStringResourceConvertible {
  case notReady

  // MARK: - Computed Properties

  var localizedStringResource: LocalizedStringResource {
    switch self {
    case .notReady:
      return "Driveline isn't ready to start recording."
    }
  }
}

enum FinishRouteError: Error, CustomLocalizedStringResourceConvertible {
  case saveFailed

  // MARK: - Computed Properties

  var localizedStringResource: LocalizedStringResource {
    "Driveline couldn't finish saving the route. Please try again."
  }
}

enum LatestDriveGPXExportError: Error, Equatable, CustomLocalizedStringResourceConvertible {
  case noFinishedDrive
  case noCoordinates
  case exportFailed

  // MARK: - Computed Properties

  var localizedStringResource: LocalizedStringResource {
    switch self {
    case .noFinishedDrive:
      return "There isn't a finished route to export."
    case .noCoordinates:
      return "The latest route doesn't contain any recorded coordinates."
    case .exportFailed:
      return "Driveline couldn't prepare the GPX file. Please try again."
    }
  }
}

// MARK: - Private helpers

private func resolveRouteRecordingService() async throws -> RouteRecordingService {
  guard let driveService = await MainActor.run(body: { IntentDependencyResolver.provider?() }) else {
    throw AppIntentDependencyError.notReady
  }
  return driveService
}

@MainActor
private func resolveModelContext() throws -> ModelContext {
  guard let modelContext = IntentDependencyResolver.modelContextProvider?() else {
    throw AppIntentDependencyError.notReady
  }
  return modelContext
}
