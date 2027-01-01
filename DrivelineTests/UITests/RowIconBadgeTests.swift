//
//  RowIconBadgeTests.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import Testing
@testable import Driveline

@MainActor
struct RowIconBadgeTests {
  @Test func fuelStopUsesFuelPumpSymbol() {
    #expect(RowIconBadge.fuelStop.systemName == "fuelpump.fill")
  }
}
