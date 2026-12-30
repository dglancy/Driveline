//
//  RouteActivityType.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

import AppIntents

enum RouteActivityType: String, AppEnum {
  case drive
  case walk

  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Route Type"
  static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
    .drive: "Driving",
    .walk: "Walking"
  ]
}
