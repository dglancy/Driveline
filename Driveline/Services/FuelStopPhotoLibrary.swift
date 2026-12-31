//
//  FuelStopPhotoLibrary.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreLocation
import Foundation
import Photos

@MainActor
enum FuelStopPhotoLibrary {

  // MARK: - Actions

  static func save(
    _ data: Data,
    location: CLLocation?,
    authorizationStatus: () -> PHAuthorizationStatus = { PHPhotoLibrary.authorizationStatus(for: .addOnly) },
    requestAuthorization: () async -> PHAuthorizationStatus = { await PHPhotoLibrary.requestAuthorization(for: .addOnly) },
    write: (Data, CLLocation?) async throws -> Void = { data, location in
      try await PHPhotoLibrary.shared().performChanges {
        let request = PHAssetCreationRequest.forAsset()
        request.location = location
        request.addResource(with: .photo, data: data, options: nil)
      }
    }
  ) async {
    var status = authorizationStatus()
    if status == .notDetermined {
      status = await requestAuthorization()
    }
    guard status == .authorized || status == .limited else { return }

    do {
      try await write(data, location)
    } catch {
      Log.ui.error("Unable to save fuel pump photo to the photo library: \(error)")
    }
  }
}
