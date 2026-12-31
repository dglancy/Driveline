//
//  OdometerReadingService.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

@MainActor
protocol OdometerReadingService {
  var hasSavedAdapter: Bool { get }
  func sampleOdometerMetres() async -> Double?
}
