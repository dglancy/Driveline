//
//  FuelLogCSVTests.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import Foundation
import Testing
@testable import Driveline

@MainActor
struct FuelLogCSVTests {

  @Test func mixedFuelExportIdentifiesUnits() {
    let charge = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    charge.fuelKind = .electricity
    charge.quantityLitres = 30
    charge.pricePerLitre = Decimal(4) / 10
    let fuel = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    fuel.fuelKind = .diesel
    let csv = String(decoding: FuelLogCSV(stops: [charge, fuel]).data, as: UTF8.self)
    #expect(csv.contains("Quantity,Amount per Unit"))
    #expect(csv.contains(",30.00,0.40,12.00,electricity,,,kWh"))
    #expect(csv.contains(",diesel,,,L"))
  }

  @Test func fileNameUsesTheLocalExportDateWithoutTime() throws {
    let exportedAt = try Date.ISO8601FormatStyle().parse("2026-12-29T02:04:05Z")
    let timeZone = try #require(TimeZone(identifier: "America/New_York"))

    let csv = FuelLogCSV(stops: [])
    let file = try csv.writeFile(exportedAt: exportedAt, timeZone: timeZone)
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

    #expect(file.lastPathComponent == "Fuel Log - Mon, 28 Dec 2026.csv")
    #expect(try Data(contentsOf: file) == csv.data)
  }

  @Test func exportsOneRecordPerSuppliedStopWithEscapedLocationAndLegacyTotal() {
    let date = Date(timeIntervalSince1970: 0)
    let first = FuelStop(recordedAt: date, driveID: nil, currencyCode: "EUR")
    first.odometerMetres = 12_345_500
    first.exactQuantityLitres = Decimal(string: "42.126")
    first.pricePerLitre = Decimal(string: "1.6") ?? 0
    first.localTotal = Decimal(string: "67.41")
    first.fuelKind = .e10Petrol
    first.octane = .ron95
    first.placeName = "Dublin, \"North\"\r\nQuay"
    first.countryName = "Ireland"
    let second = FuelStop(recordedAt: date.addingTimeInterval(-60), driveID: nil, currencyCode: "EUR")
    second.placeName = "Unresolved station"
    second.quantityLitres = 10
    second.pricePerLitre = Decimal(string: "1.235") ?? 0

    let csv = String(decoding: FuelLogCSV(stops: [first, second], timeZone: .gmt).data, as: UTF8.self)
    #expect(csv == [
      "Date,Odometer (km),Litres,Amount per Litre,Total,Fuel Type,Octane,Location",
      "01/01/1970,12345.5,42.13,1.60,67.41,e10Petrol,95,\"Dublin, \"\"North\"\"\r\nQuay, Ireland\"",
      "31/12/1969,,10.00,1.235,12.35,,,",
      ""
    ].joined(separator: "\r\n"))
  }
}
