//
//  OdometerReadingService.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation

enum OdometerEndpoint {
  case departure
  case arrival
  case fuelStop
}

@MainActor
protocol OdometerReadingService {
  var hasSavedAdapter: Bool { get }
  var savedAdapterID: UUID? { get }
  func sampleOdometerMetres(at endpoint: OdometerEndpoint) async -> Double?
}

extension OdometerReadingService {
  var savedAdapterID: UUID? { nil }
}
