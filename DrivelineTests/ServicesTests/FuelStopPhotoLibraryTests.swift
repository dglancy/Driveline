//
//  FuelStopPhotoLibraryTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation
import Photos
import Testing
@testable import Driveline

@MainActor
struct FuelStopPhotoLibraryTests {

  @Test(arguments: [
    PHAuthorizationStatus.authorized, .limited, .denied, .restricted
  ])
  func usesExistingAuthorization(_ status: PHAuthorizationStatus) async {
    let photo = Data([1, 2, 3])
    var writes: [Data] = []

    await FuelStopPhotoLibrary.save(
      photo,
      authorizationStatus: { status },
      requestAuthorization: {
        Issue.record("Unexpected Photos authorization prompt")
        return .denied
      },
      write: { writes.append($0) }
    )

    #expect(writes == (status == .authorized || status == .limited ? [photo] : []))
  }

  @Test(arguments: [PHAuthorizationStatus.authorized, .denied])
  func requestsAuthorizationOnFirstCapture(_ response: PHAuthorizationStatus) async {
    let photo = Data([1, 2, 3])
    var requests = 0
    var writes: [Data] = []

    await FuelStopPhotoLibrary.save(
      photo,
      authorizationStatus: { .notDetermined },
      requestAuthorization: {
        requests += 1
        return response
      },
      write: { writes.append($0) }
    )

    #expect(requests == 1)
    #expect(writes == (response == .authorized ? [photo] : []))
  }
}
