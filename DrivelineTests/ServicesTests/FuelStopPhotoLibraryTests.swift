//
//  FuelStopPhotoLibraryTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreLocation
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
      location: nil,
      authorizationStatus: { status },
      requestAuthorization: {
        Issue.record("Unexpected Photos authorization prompt")
        return .denied
      },
      write: { data, location in
        #expect(location == nil)
        writes.append(data)
      }
    )

    #expect(writes == (status == .authorized || status == .limited ? [photo] : []))
  }

  @Test
  func passesCaptureLocationToPhotoLibrary() async {
    let photo = Data([1, 2, 3])
    let location = CLLocation(latitude: 53.35, longitude: -6.26)
    var savedLocation: CLLocation?

    await FuelStopPhotoLibrary.save(
      photo,
      location: location,
      authorizationStatus: { .authorized },
      write: { data, location in
        #expect(data == photo)
        savedLocation = location
      }
    )

    #expect(savedLocation == location)
  }

  @Test(arguments: [PHAuthorizationStatus.authorized, .denied])
  func requestsAuthorizationOnFirstCapture(_ response: PHAuthorizationStatus) async {
    let photo = Data([1, 2, 3])
    var requests = 0
    var writes: [Data] = []

    await FuelStopPhotoLibrary.save(
      photo,
      location: nil,
      authorizationStatus: { .notDetermined },
      requestAuthorization: {
        requests += 1
        return response
      },
      write: { data, location in
        #expect(location == nil)
        writes.append(data)
      }
    )

    #expect(requests == 1)
    #expect(writes == (response == .authorized ? [photo] : []))
  }
}
