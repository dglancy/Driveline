//
//  RouteEditor.swift
//  Driveline
//
//  Created by Damien Glancy on 16/06/2026.
//

import Foundation

enum RouteEditor {

  // MARK: - Actions

  static func apply(name: String, startPlace: String, endPlace: String, to route: Route) {
    let trimmedName = name.trimmingCharacters(in: .whitespaces)
    route.name = trimmedName.isEmpty ? nil : trimmedName
    let trimmedStart = startPlace.trimmingCharacters(in: .whitespaces)
    route.startPlaceName = trimmedStart.isEmpty ? nil : trimmedStart
    let trimmedEnd = endPlace.trimmingCharacters(in: .whitespaces)
    route.endPlaceName = trimmedEnd.isEmpty ? nil : trimmedEnd
  }
}
