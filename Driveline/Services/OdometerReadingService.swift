//
//  OdometerReadingService.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

enum OdometerEndpoint {
  case departure
  case arrival
}

@MainActor
protocol OdometerReadingService {
  var hasSavedAdapter: Bool { get }
  func prepareForArrival()
  func sampleOdometerMetres(at endpoint: OdometerEndpoint) async -> Double?
}
