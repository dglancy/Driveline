//
//  PumpDisplayReadingTests.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import CoreGraphics
import Foundation
import Testing
@testable import Driveline

struct PumpDisplayReadingTests {
  @Test(arguments: ["EUR", "EUR cents", nil] as [String?])
  func rejectsSaleDigitsMistakenForQuantityAndUnitPrice(currency: String?) {
    for total in ["107.12", nil] as [String?] {
      let extraction = PumpPhotoIntelligence.Extraction(
        quantity: "107.72", quantityUnit: "L", unitPrice: "107.12", priceUnit: "L",
        saleTotal: total, priceCurrency: currency
      )
      #expect(extraction.reading == nil)
    }
  }

  @Test func rejectsUnverifiedEuroTotalAboveTheScanThreshold() {
    let extraction = PumpPhotoIntelligence.Extraction(
      quantity: "90", quantityUnit: "L", unitPrice: "2.3", priceUnit: "L",
      saleTotal: nil, priceCurrency: "EUR"
    )
    #expect(extraction.reading == nil)
  }

  @Test func rejectsInconsistentLabelledVisionReading() {
    #expect(PumpPhotoScanner.heuristicReading(from: [
      "107.72 Litres", "Price per L 107.12 EUR", "Total 107.12 EUR"
    ]) == nil)
  }

  @Test(arguments: [false, true])
  func readsTheSaleDisplayWithPricesForOtherGradesNearby(needsReread: Bool) throws {
    let observations = [
      observation(["€"], x: 0.36, y: 0.69, width: 0.02),
      observation(needsReread ? ["100.12", "109.12"] : ["107.12"], x: 0.46, y: 0.66, width: 0.17, height: 0.10),
      observation(["This Sale"], x: 0.65, y: 0.69, width: 0.12),
      observation(["58.25"], x: 0.49, y: 0.57, width: 0.11, height: 0.06),
      observation(["Litres"], x: 0.65, y: 0.59, width: 0.08),
      observation(["Minimum Delivery 5 Litres"], x: 0.65, y: 0.56, width: 0.09),
      observation(["175.9"], x: 0.27, y: 0.60, width: 0.06),
      observation(["Cent Per Litre"], x: 0.47, y: 0.44, width: 0.10),
      observation(needsReread ? ["1839"] : ["183.9"], x: 0.49, y: 0.36, width: 0.07),
      observation(["189.9"], x: 0.27, y: 0.33, width: 0.06)
    ]
    if needsReread {
      #expect(PumpPhotoScanner.displayReading(from: observations) == nil)
    }
    let reading = try #require(PumpPhotoScanner.displayReading(from: observations) { bounds in
      #expect(bounds == observations[1].bounds)
      return needsReread ? [Decimal(10_712) / 100] : []
    })
    #expect(reading.quantity == Decimal(5_825) / 100)
    #expect(reading.unitPrice == Decimal(1_839) / 1_000)
    #expect(reading.observedTotal == Decimal(10_712) / 100)
    #expect(reading.currencyCode == "EUR")
  }

  private func observation(
    _ candidates: [String], x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat = 0.04
  ) -> PumpPhotoScanner.TextObservation {
    .init(candidates: candidates, bounds: CGRect(x: x, y: y, width: width, height: height))
  }
}
