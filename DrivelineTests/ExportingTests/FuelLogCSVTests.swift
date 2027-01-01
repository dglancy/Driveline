//
//  FuelLogCSVTests.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import Foundation
import Testing
@testable import Driveline

struct FuelLogCSVTests {

  @Test func fileNameUsesTheLocalExportDateWithoutTime() throws {
    let exportedAt = try Date.ISO8601FormatStyle().parse("2026-12-29T02:04:05Z")
    let timeZone = try #require(TimeZone(identifier: "America/New_York"))

    #expect(FuelLogCSV.fileName(exportedAt: exportedAt, timeZone: timeZone) == "Fuel Log - Mon, 28 Dec 2026.csv")
  }

  @Test func exportsOneRecordPerSuppliedStopWithEscapedLocationAndLegacyTotal() {
    let date = Date(timeIntervalSince1970: 0)
    let first = FuelStop(recordedAt: date, driveID: nil, currencyCode: "EUR")
    first.odometerMetres = 12_345_500
    first.exactQuantityLitres = Decimal(string: "42.125")
    first.pricePerLitre = Decimal(string: "1.6") ?? 0
    first.localTotal = Decimal(string: "67.41")
    first.fuelKind = .e10Petrol
    first.octane = .ron95
    first.placeName = "Dublin, \"North\"\r\nQuay"
    first.countryName = "Ireland"
    let second = FuelStop(recordedAt: date.addingTimeInterval(-60), driveID: nil, currencyCode: "EUR")
    second.placeName = "Unresolved station"
    second.quantityLitres = 10
    second.pricePerLitre = Decimal(string: "1.25") ?? 0

    let csv = String(decoding: FuelLogCSV(stops: [first, second]).data, as: UTF8.self)
    #expect(csv == [
      "Date and Time,Odometer (km),Litres,Amount per Litre,Total,Fuel Type,Octane,Location",
      "1970-01-01T00:00:00Z,12345.5,42.125,1.6,67.41,e10Petrol,95,\"Dublin, \"\"North\"\"\r\nQuay, Ireland\"",
      "1969-12-31T23:59:00Z,,10,1.25,12.5,,,",
      ""
    ].joined(separator: "\r\n"))
  }
}
