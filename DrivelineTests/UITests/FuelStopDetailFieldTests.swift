//
//  FuelStopDetailFieldTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import MapKit
import SwiftUI
import Testing
import UIKit
@testable import Driveline

struct FuelStopDetailFieldTests {
  @MainActor
  @Test
  func mapPinUsesProjectAccentColor() {
    #expect(FuelStopMap.pinColor == Color.accentColor)
  }

  @MainActor
  @Test(arguments: [false, true], [CGFloat(2), CGFloat(3)])
  func mapSnapshotMatchesStopAndDisplay(isDark: Bool, scale: CGFloat) {
    let request = FuelStopMapRequest(
      latitude: 53.35, longitude: -6.26, size: CGSize(width: 390, height: 230), scale: scale, isDark: isDark
    )
    let options = request.options

    #expect(abs(options.region.center.latitude - request.latitude) < 0.000001)
    #expect(abs(options.region.center.longitude - request.longitude) < 0.000001)
    #expect(options.size == request.size)
    #expect(options.traitCollection.displayScale == request.scale)
    #expect(options.traitCollection.userInterfaceStyle == (isDark ? .dark : .light))
  }

  @MainActor
  @Test(arguments: FuelStopDetailField.allCases)
  func detailFieldHasAvailableSystemImage(field: FuelStopDetailField) {
    #expect(UIImage(systemName: field.rawValue) != nil)
    let renderer = ImageRenderer(content: FuelPhotoFieldIcon(symbol: field.rawValue))
    #expect(renderer.uiImage != nil)
  }
}
