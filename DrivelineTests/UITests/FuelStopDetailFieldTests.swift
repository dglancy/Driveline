//
//  FuelStopDetailFieldTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI
import Testing
import UIKit
@testable import Driveline

struct FuelStopDetailFieldTests {
  @MainActor
  @Test(arguments: FuelStopDetailField.allCases)
  func detailFieldHasAvailableSystemImage(field: FuelStopDetailField) {
    #expect(UIImage(systemName: field.rawValue) != nil)
    let renderer = ImageRenderer(content: FuelPhotoFieldIcon(symbol: field.rawValue))
    #expect(renderer.uiImage != nil)
  }
}
