//
//  FuelStopDraft.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreLocation
import Foundation

struct FuelStopDraft {

  // MARK: - Properties

  var fuelKind: FuelKind?
  var quantity = ""
  var price = ""
  var odometer = ""
  var recordedAt = Date.now
  var placeName = ""
  var latitude = ""
  var longitude = ""
  var temperature = ""
  var weather = ""

  // MARK: - Lifecycle

  init(stop: FuelStop?, presenter: FuelStopPresenter, defaultFuelKind: FuelKind = .e10Petrol) {
    guard let stop else {
      fuelKind = defaultFuelKind
      return
    }
    fuelKind = stop.fuelKind
    quantity = presenter.number(stop.quantityLitres / presenter.litresPerUnit)
    price = presenter.decimal(stop.pricePerLitre * Decimal(presenter.litresPerUnit))
    odometer = presenter.number(stop.odometerMetres.map { $0 / presenter.metresPerUnit })
    recordedAt = stop.recordedAt
    placeName = stop.placeName ?? ""
    latitude = presenter.number(stop.latitude)
    longitude = presenter.number(stop.longitude)
    temperature = presenter.number(stop.temperatureCelsius)
    weather = stop.weatherCondition ?? ""
  }

  // MARK: - Actions

  func isValid(using presenter: FuelStopPresenter) -> Bool {
    guard let quantity = presenter.parse(quantity), quantity > 0,
          (quantity * presenter.litresPerUnit).isFinite,
          let price = presenter.parsePrice(price), price > 0 else { return false }
    if !odometer.isEmpty {
      guard let value = presenter.parse(odometer), value >= 0,
            (value * presenter.metresPerUnit).isFinite else { return false }
    }
    if !latitude.isEmpty || !longitude.isEmpty {
      guard let latitude = presenter.parse(latitude), let longitude = presenter.parse(longitude),
            CLLocationCoordinate2DIsValid(.init(latitude: latitude, longitude: longitude)) else { return false }
    }
    return temperature.isEmpty || presenter.parse(temperature) != nil
  }

  func hasMetadataChanges(from original: Self) -> Bool {
    recordedAt != original.recordedAt || placeName != original.placeName
      || latitude != original.latitude || longitude != original.longitude
      || temperature != original.temperature || weather != original.weather
  }

  func apply(to stop: FuelStop, original: Self, using presenter: FuelStopPresenter) {
    if let fuelKind, fuelKind != original.fuelKind || stop.fuelKind == nil {
      stop.fuelKind = fuelKind
    }
    if quantity != original.quantity, let amount = presenter.parse(quantity) {
      stop.quantityLitres = amount * presenter.litresPerUnit
    }
    if price != original.price, let amount = presenter.parsePrice(price) {
      stop.pricePerLitre = amount / Decimal(presenter.litresPerUnit)
    }
    if odometer != original.odometer {
      stop.odometerMetres = presenter.parse(odometer).map { $0 * presenter.metresPerUnit }
      stop.odometerRequestedAt = nil
      stop.odometerAdapterID = nil
    }
    if recordedAt != original.recordedAt { stop.recordedAt = recordedAt }
    if placeName != original.placeName { stop.placeName = placeName.isEmpty ? nil : placeName }
    if latitude != original.latitude { stop.latitude = presenter.parse(latitude) }
    if longitude != original.longitude { stop.longitude = presenter.parse(longitude) }
    if temperature != original.temperature { stop.temperatureCelsius = presenter.parse(temperature) }
    if weather != original.weather { stop.weatherCondition = weather.isEmpty ? nil : weather }
  }
}
