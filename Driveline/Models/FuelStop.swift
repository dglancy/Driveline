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

  var recordedAt: Date = Date()
  var fuelKindRawValue: String?
  var octaneRawValue: String?
  var quantityLitres: Double = 0
  var pricePerLitre: Decimal = 0
  var currencyCode: String = ""
  var odometerMetres: Double?
  var odometerRequestedAt: Date?
  var odometerAdapterID: UUID?
  var driveID: UUID?
  var placeName: String?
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

  var fuelRate: FuelRate? {
    get { rateData.flatMap { try? JSONDecoder().decode(FuelRate.self, from: $0) } }
    set { rateData = newValue.flatMap { try? JSONEncoder().encode($0) } }
  }

  var fuelKind: FuelKind? {
    get { fuelKindRawValue.flatMap(FuelKind.init(rawValue:)) }
    set { fuelKindRawValue = newValue?.rawValue }
  }

  var octane: FuelOctane? {
    get { octaneRawValue.flatMap(FuelOctane.init(rawValue:)) }
    set { octaneRawValue = newValue?.rawValue }
  }

  // MARK: - Lifecycle

  init(recordedAt: Date, driveID: UUID?, currencyCode: String) {
    self.recordedAt = recordedAt
    self.driveID = driveID
    self.currencyCode = currencyCode
  }
}
