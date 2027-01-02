//
//  FuelOctane.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

enum FuelOctane: String, CaseIterable, Sendable {
  case ron95 = "95"
  case ron97 = "97"
  case ron98 = "98"
  case ron99 = "99"
  case ron100 = "100"
  case ron102 = "102"
  case aki85 = "85"
  case aki87 = "87"
  case aki88 = "88"
  case aki89 = "89"
  case aki90 = "90"
  case aki91 = "91"
  case aki92 = "92"
  case aki93 = "93"
  case aki94 = "94"

  enum RatingSystem: String, Sendable {
    case ron = "RON"
    case aki = "AKI"
  }

  var ratingSystem: RatingSystem {
    switch self {
    case .ron95, .ron97, .ron98, .ron99, .ron100, .ron102: .ron
    case .aki85, .aki87, .aki88, .aki89, .aki90, .aki91, .aki92, .aki93, .aki94: .aki
    }
  }
}

enum OctaneRatingMethods: String, Sendable {
  case both, ron, aki

  static let preferenceKey = "PreferredOctaneRatingMethods"

  var grades: [FuelOctane] {
    switch self {
    case .both: FuelOctane.allCases
    case .ron: FuelOctane.allCases.filter { $0.ratingSystem == .ron }
    case .aki: FuelOctane.allCases.filter { $0.ratingSystem == .aki }
    }
  }

  func defaultGrade(for preferred: FuelOctane?) -> FuelOctane {
    if let preferred, grades.contains(preferred) { return preferred }
    return self == .aki ? .aki87 : .ron95
  }
}
