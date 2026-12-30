//
//  FinishDriveIntent.swift
//  Driveline
//
//  Created by Damien Glancy on 07/06/2026.
//

import AppIntents

struct FinishDriveIntent: LiveActivityIntent {

  // MARK: - Computed Properties

  static var title: LocalizedStringResource { "Finish Route" }

  @Parameter(title: "Route Type", default: .drive)
  var routeType: RouteActivityType?

  // MARK: - Actions

  func perform() async throws -> some IntentResult {
    .result()
  }
}

struct FinishWalkIntent: LiveActivityIntent {

  // MARK: - Computed Properties

  static var title: LocalizedStringResource { "Finish walk" }
  static let isDiscoverable = false

  // MARK: - Actions

  func perform() async throws -> some IntentResult {
    .result()
  }
}
