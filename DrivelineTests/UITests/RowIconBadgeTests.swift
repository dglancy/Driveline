//
//  RowIconBadgeTests.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import Foundation
import Testing
@testable import Driveline

@MainActor
struct RowIconBadgeTests {
  @Test(arguments: FuelKind.allCases)
  func fuelStopUsesFuelTypeSymbol(kind: FuelKind) {
    let expected = kind == .electricity ? "ev.charging.plug.fill" : "fuelpump.fill"
    #expect(RowIconBadge.fuelStop(for: kind).systemName == expected)
  }

  @Test func unrecordedStopUsesPumpAndFallbackLabel() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_US"), currencyCode: "USD")
    #expect(RowIconBadge.fuelStop(for: nil).systemName == "fuelpump.fill")
    #expect(presenter.fuelKindLabel == "Not Recorded")
  }

  @Test func fuelTypeLabelUsesRowLocale() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "fr_FR"), currencyCode: "EUR", fuelKind: .electricity)
    #expect(presenter.fuelKindLabel == "Électricité")
  }
}
