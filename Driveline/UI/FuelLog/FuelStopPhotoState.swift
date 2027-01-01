//
//  FuelStopPhotoState.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI

@MainActor
@Observable
final class FuelStopPhotoState {
  private var scanTask: Task<Void, Never>?
  private(set) var image: Data?
  private(set) var originalPhoto: Data?
  private(set) var isHistorical = false
  private(set) var isScanning = false
  var hasError = false

  @discardableResult
  func scan(
    historical: Bool,
    fuelKind: FuelKind? = nil,
    load: @escaping @MainActor () async throws -> Data?,
    extract: PumpPhotoScanner.Extractor? = nil,
    apply: @escaping @MainActor (PumpPhotoScan) -> Void
  ) -> Task<Void, Never> {
    scanTask?.cancel()
    isScanning = true
    hasError = false
    let task = Task {
      do {
        guard let data = try await load() else { throw CocoaError(.fileReadUnknown) }
        let scan = try await PumpPhotoScanner.scan(data, fuelKind: fuelKind, extract: extract)
        try Task.checkCancellation()
        image = scan.image
        originalPhoto = data
        isHistorical = historical
        apply(scan)
      } catch {
        guard !Task.isCancelled else { return }
        hasError = true
      }
      isScanning = false
      scanTask = nil
    }
    scanTask = task
    return task
  }

  func cancel() {
    scanTask?.cancel()
    scanTask = nil
    isScanning = false
  }
}
