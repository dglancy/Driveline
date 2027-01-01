//
//  FuelStop.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation
import SwiftData

@Model
final class FuelStop {

  // MARK: - Properties

  var deletedAt: Date?
  var recordedAt: Date = Date()
  var fuelKindRawValue: String?
  var octaneRawValue: String?
  // The existing storage fields hold kWh and price per kWh for electricity.
  var quantityLitres: Double = 0
  var pricePerLitre: Decimal = 0
  var currencyCode: String = ""
  var odometerMetres: Double?
  var odometerRequestedAt: Date?
  var odometerAdapterID: UUID?
  var driveID: UUID?
  var placeName: String?
  var countryName: String?
  var latitude: Double?
  var longitude: Double?
  var temperatureCelsius: Double?
  var weatherCondition: String?
  var metadataRequestID: UUID?
  @Attribute(.externalStorage) var pumpPhoto: Data?
  var photoImportID: UUID?
  var exactQuantityLitres: Decimal?
  var localTotal: Decimal?
  var convertedTotal: Decimal?
  var homeCurrencyCode: String?
  var rateData: Data?
  var pumpReadingData: Data?
  var needsCurrencyDetection: Bool?

  // MARK: - Computed Properties

  var locationName: String? {
    guard let country = countryName?.trimmingCharacters(in: .whitespacesAndNewlines), !country.isEmpty else { return nil }
    guard let place = placeName?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty else { return country }
    let lastComponent = place.components(separatedBy: ",").last?.trimmingCharacters(in: .whitespacesAndNewlines)
    return lastComponent?.localizedCaseInsensitiveCompare(country) == .orderedSame ? place : "\(place), \(country)"
  }

  var fuelRate: FuelRate? {
    get { rateData.flatMap { try? JSONDecoder().decode(FuelRate.self, from: $0) } }
    set { rateData = newValue.flatMap { try? JSONEncoder().encode($0) } }
  }

  var fuelKind: FuelKind? {
    get { fuelKindRawValue.flatMap(FuelKind.init(rawValue:)) }
    set {
      fuelKindRawValue = newValue?.rawValue
      if newValue == .electricity {
        octaneRawValue = nil
        pumpReadingData = nil
      }
    }
  }

  var octane: FuelOctane? {
    get { octaneRawValue.flatMap(FuelOctane.init(rawValue:)) }
    set { octaneRawValue = fuelKind == .electricity ? nil : newValue?.rawValue }
  }

  // MARK: - Lifecycle

  init(recordedAt: Date, driveID: UUID?, currencyCode: String) {
    self.recordedAt = recordedAt
    self.driveID = driveID
    self.currencyCode = currencyCode
  }
}
