//
//  FuelStopCameraRequestTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI
import Testing
@testable import Driveline

@MainActor
struct FuelStopCameraRequestTests {

  @Test func waitsForSceneToBecomeActiveAfterPermissionIsGranted() {
    let request = FuelStopCameraRequest.ready

    #expect(!request.canPresent(in: .inactive))
    #expect(!request.canPresent(in: .background))
    #expect(request.canPresent(in: .active))
  }

  @Test func consumesEachPresentationRequestOnce() {
    var request = FuelStopCameraRequest.ready

    let startedWhileInactive = request.beginPresentation(in: .inactive)
    #expect(!startedWhileInactive)
    #expect(request == .ready)

    let startedWhileActive = request.beginPresentation(in: .active)
    let startedAgain = request.beginPresentation(in: .active)
    #expect(startedWhileActive)
    #expect(request == .presenting)
    #expect(!startedAgain)
  }

  @Test func activeSceneWaitsForPermission() {
    #expect(!FuelStopCameraRequest.idle.canPresent(in: .active))
    #expect(!FuelStopCameraRequest.requestingPermission.canPresent(in: .active))
  }
}
