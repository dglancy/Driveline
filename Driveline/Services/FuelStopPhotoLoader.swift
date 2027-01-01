//
//  FuelStopPhotoLoader.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import CoreGraphics
import Foundation
import SwiftData

@ModelActor
actor FuelStopPhotoLoader {
  @concurrent
  static func load(
    id: PersistentIdentifier,
    container: ModelContainer
  ) async -> (data: Data, preview: CGImage)? {
    let loader = FuelStopPhotoLoader(modelContainer: container)
    guard let data = await loader.photoData(for: id),
          let preview = await PumpPhotoScanner.preview(data),
          !Task.isCancelled else { return nil }
    return (data, preview)
  }

  private func photoData(for id: PersistentIdentifier) -> Data? {
    guard !Task.isCancelled else { return nil }
    return self[id, as: FuelStop.self]?.pumpPhoto
  }
}
