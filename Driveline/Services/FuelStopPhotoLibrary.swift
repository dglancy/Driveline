//
//  FuelStopPhotoLibrary.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation
import Photos

@MainActor
enum FuelStopPhotoLibrary {

  // MARK: - Actions

  static func save(
    _ data: Data,
    authorizationStatus: () -> PHAuthorizationStatus = { PHPhotoLibrary.authorizationStatus(for: .addOnly) },
    requestAuthorization: () async -> PHAuthorizationStatus = { await PHPhotoLibrary.requestAuthorization(for: .addOnly) },
    write: (Data) async throws -> Void = { data in
      try await PHPhotoLibrary.shared().performChanges {
        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
      }
    }
  ) async {
    var status = authorizationStatus()
    if status == .notDetermined {
      status = await requestAuthorization()
    }
    guard status == .authorized || status == .limited else { return }

    do {
      try await write(data)
    } catch {
      Log.ui.error("Unable to save fuel pump photo to the photo library: \(error)")
    }
  }
}
