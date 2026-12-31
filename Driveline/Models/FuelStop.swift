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

  // MARK: - Lifecycle

  init(recordedAt: Date, driveID: UUID?, currencyCode: String) {
    self.recordedAt = recordedAt
    self.driveID = driveID
    self.currencyCode = currencyCode
  }
}
