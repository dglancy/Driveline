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

  @Test func refusesConflictingTransactionsAndKeepsClearQuantity() {
    let rows = [
      observation(["€"], x: 0.30, y: 0.72, width: 0.03),
      observation(["60.00", "80.00"], x: 0.42, y: 0.72, width: 0.16),
      observation(["This Sale"], x: 0.65, y: 0.72, width: 0.12),
      observation(["40.00"], x: 0.44, y: 0.60, width: 0.14),
      observation(["Litres"], x: 0.65, y: 0.60, width: 0.08),
      observation(["Cent Per Litre"], x: 0.47, y: 0.44, width: 0.10),
      observation(["150.0", "200.0"], x: 0.49, y: 0.36, width: 0.07)
    ]
    #expect(PumpPhotoScanner.displayReading(from: rows) == nil)
    #expect(PumpPhotoScanner.quantitySuggestion(from: rows) == 40)
  }

  @Test func kronerAloneCannotEstablishCurrency() throws {
    let rows = [
      observation(["606,75"], x: 0.42, y: 0.72, width: 0.16),
      observation(["Kr"], x: 0.65, y: 0.72, width: 0.05),
      observation(["36,03"], x: 0.44, y: 0.60, width: 0.14),
      observation(["L"], x: 0.65, y: 0.60, width: 0.04),
      observation(["Kr/L"], x: 0.47, y: 0.44, width: 0.10),
      observation(["16,84"], x: 0.49, y: 0.36, width: 0.07)
    ]
    let reading = try #require(PumpPhotoScanner.displayReading(from: rows))
    #expect(reading.currencyCode == nil)
    #expect(reading.needsReview == true)
  }

  @Test func retainsCorrectedTotalAboveOldThreshold() throws {
    let reading = try #require(PumpPhotoIntelligence.Extraction(
      quantity: "5349", quantityUnit: "L", unitPrice: "3099", priceUnit: "L",
      saleTotal: "16577", priceCurrency: "EUR"
    ).reading)
    #expect(reading.observedTotal == Decimal(16_577) / 100)
    #expect(reading.needsReview == true)
  }

  @MainActor
  @Test func replacementClearsSuggestionsAndKeepsManualEdits() {
    var fields = FuelPhotoFields()
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let metadata = PumpPhotoMetadata(properties: [:])
    let reading = PumpReading(
      quantity: Decimal(4_933) / 100, unitPrice: Decimal(2_242) / 1_000,
      quantityUnit: .litres, priceUnit: .litres, currencyCode: "EUR", observedTotal: Decimal(11_061) / 100
    )
    fields.apply(.init(image: Data(), reading: reading, metadata: metadata), historical: false, using: presenter)
    #expect(fields.localTotal(using: presenter) == reading.observedTotal)
    let displayed = presenter.totalCost(litres: 49.33, perLitre: 2.242, observedTotal: reading.observedTotal)
    #expect(displayed == presenter.money(110.61))
    fields.price = "2"
    #expect(fields.localTotal(using: presenter) == Decimal(9_866) / 100)
    fields.apply(.init(image: Data(), reading: nil, metadata: metadata), historical: false, using: presenter)
    #expect(fields.price == "2")
    #expect(fields.quantity.isEmpty)
    #expect(fields.currencyCode == nil)
    fields.price = ""
    fields.apply(.init(image: Data(), reading: nil, metadata: metadata, suggestedLitres: 40), historical: false, using: presenter)
    #expect(fields.quantity == "40")
    #expect(fields.needsReview)
    #expect(!fields.isValid(using: presenter))
  }

  private func observation(
    _ candidates: [String], x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat = 0.04
  ) -> PumpPhotoScanner.TextObservation {
    .init(candidates: candidates, bounds: CGRect(x: x, y: y, width: width, height: height))
  }
}
