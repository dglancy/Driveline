//
//  PumpPhotoFixtureTests.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import CoreGraphics
import Foundation
import Testing
@testable import Driveline

@Suite(.serialized)
struct PumpPhotoFixtureTests {
  private final class Resources {}

  @Test
  func readsPencePanelsAfterRGBConversion() async throws {
    let url = try #require(Bundle(for: Resources.self).url(forResource: "11-UK-Tokheim", withExtension: "jpeg"))
    let scan = try await PumpPhotoScanner.scan(Data(contentsOf: url)) { image, _ in
      guard let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      ) else { return nil }
      context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
      guard let converted = context.makeImage() else { return nil }
      let label = PumpPhotoScanner.TextObservation(candidates: ["Pence Per Litre"], bounds: .zero)
      return PumpDisplay(panelsIn: converted, observations: [label])?.reading(image: converted)
    }
    let reading = try #require(scan.reading)
    #expect(reading.quantity == Decimal(5_472) / 100)
    #expect(reading.unitPrice == Decimal(1_719) / 1_000)
    #expect(reading.observedTotal == Decimal(9_406) / 100)
    #expect(reading.currencyCode == "GBP")
  }

  @Test(arguments: [
    ("08-UK-Esso-B", "Price Per", 11_973),
    ("11-UK-Tokheim", "Pence Per Litre", 9_406),
    ("16-Germany-Tokheim", "Preis je Liter", 12_246)
  ])
  func retriesMissingOrInaccurateDisplayReadings(name: String, label: String, cents: Int) async throws {
    let url = try #require(Bundle(for: Resources.self).url(forResource: name, withExtension: "jpeg"))
    let scan = try await PumpPhotoScanner.scan(Data(contentsOf: url)) { image, _ in
      let weakReading = PumpReading(
        quantity: 61.12, unitPrice: 1.95, quantityUnit: .litres, priceUnit: .litres,
        currencyCode: "GBP", observedTotal: 119.17
      )
      let observation = PumpPhotoScanner.TextObservation(candidates: [label], bounds: .zero)
      let initial: PumpPhotoScanner.Analysis = (label == "Price Per" ? weakReading : nil, [observation])
      return PumpPhotoScanner.refine(initial, in: image).reading
    }
    #expect(scan.reading?.observedTotal == Decimal(cents) / 100)
    if label == "Pence Per Litre" {
      let reading = try #require(scan.reading)
      #expect(reading.quantity == Decimal(5_472) / 100)
      #expect(reading.unitPrice == Decimal(1_719) / 1_000)
      #expect(reading.currencyCode == "GBP")
      #expect(reading.source == "sevenSegment")
    }
  }

  @Test(arguments: [
    ("01-Ireland-Gilbarco", 5033, 1979, 9960, "EUR"),
    ("02-Austria-Tatsuno", 4933, 2242, 11061, "EUR"),
    ("03-Ireland-Gilbarco", 5915, 1999, 11824, "EUR"),
    ("04-Switzerland-Tokheim", 5293, 2350, 12439, "CHF"),
    ("05-UK-Esso", 5870, 1899, 11147, "GBP"),
    ("06-Italy-Tokheim", 3968, 2539, 10075, "EUR"),
    ("07-UK-Esso-A", 6112, 1959, 11973, "GBP"),
    ("08-UK-Esso-B", 6112, 1959, 11973, "GBP"),
    ("09-Germany-Tokheim", 5349, 3099, 16577, "EUR"),
    ("10-Ireland-Gilbarco", 5249, 1909, 10020, "EUR"),
    ("11-UK-Tokheim", 5472, 1719, 9406, "GBP"),
    ("12-Ireland-Gilbarco", 5867, 2079, 12197, "EUR"),
    ("13-Ireland-Gilbarco", 6129, 2059, 12620, "EUR"),
    ("14-Ireland-Gilbarco", 5983, 1799, 10763, "EUR"),
    ("15-Ireland-Gilbarco", 5825, 1839, 10712, "EUR"),
    ("16-Germany-Tokheim", 5021, 2439, 12246, "EUR"),
    ("17-Ireland-Gilbarco", 6437, 1889, 12159, "EUR"),
    ("18-Sweden-Gilbarco", 3603, 16840, 60675, "SEK"),
    ("19-Norway-Gilbarco", 5873, 21830, 128208, "NOK")
  ])
  func readsDisplayWithoutAppleIntelligence(
    name: String, hundredths: Int, thousandths: Int, cents: Int, currency: String
  ) async throws {
    let url = try #require(Bundle(for: Resources.self).url(forResource: name, withExtension: "jpeg"))
    let scan = try await PumpPhotoScanner.scan(Data(contentsOf: url)) { image, _ in
      PumpPhotoScanner.analyze(image).reading
    }
    #expect(scan.metadata.latitude == nil)
    #expect(scan.metadata.longitude == nil)
    #expect(scan.metadata.recordedAt == nil)
    let reading = try #require(scan.reading)
    #expect(reading.quantity == Decimal(hundredths) / 100)
    #expect(reading.unitPrice == Decimal(thousandths) / 1_000)
    #expect(reading.observedTotal == Decimal(cents) / 100)
    #expect(reading.quantityUnit == .litres)
    #expect(reading.priceUnit == .litres)
    #expect(reading.currencyCode == currency)
  }
}
