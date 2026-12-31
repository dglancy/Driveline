//
//  OdometerEndpointRetry.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation

@MainActor
enum OdometerEndpointRetry {
  static let maximumAttempts = 4

  static func sample(
    isConnected: () -> Bool,
    connect: (Int) async -> Bool,
    read: (Int) async -> Double?,
    canContinue: () -> Bool,
    retryDelay: Duration = .milliseconds(500)
  ) async -> Double? {
    var connectionAttempts = 0
    var readAttempts = 0

    while !Task.isCancelled, canContinue(), readAttempts < maximumAttempts {
      if !isConnected() {
        guard connectionAttempts < maximumAttempts else { return nil }
        connectionAttempts += 1
        if !(await connect(connectionAttempts)) {
          guard connectionAttempts < maximumAttempts else { return nil }
          try? await Task.sleep(for: retryDelay)
          continue
        }
      }

      guard !Task.isCancelled, canContinue() else { return nil }
      readAttempts += 1
      if let metres = await read(readAttempts) {
        return !Task.isCancelled && canContinue() ? metres : nil
      }

      if readAttempts < maximumAttempts {
        try? await Task.sleep(for: retryDelay)
      }
    }
    return nil
  }
}
