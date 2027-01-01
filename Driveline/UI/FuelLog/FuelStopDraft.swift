//
//  FuelStopDraft.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation

struct FuelStopDraft {

  // MARK: - Properties

  var fuelKind: FuelKind? {
    didSet {
      if fuelKind == .electricity { octane = nil }
    }
  }
  var octane: FuelOctane?
  var photoFields = FuelPhotoFields()
  var odometer = ""
  var placeName = ""
  var countryName = ""
  var temperature = ""
  var weather = ""

  // MARK: - Lifecycle

  init(
    stop: FuelStop?, presenter: FuelStopPresenter,
    defaultFuelKind: FuelKind = .e10Petrol, defaultOctane: FuelOctane = .ron95
  ) {
    guard let stop else {
      fuelKind = defaultFuelKind
      octane = defaultFuelKind == .electricity ? nil : defaultOctane
      return
    }
    var presenter = presenter
    presenter.fuelKind = stop.fuelKind
    fuelKind = stop.fuelKind
    octane = stop.octane
    photoFields.quantity = stop.exactQuantityLitres.map { presenter.decimal($0 / presenter.decimalLitresPerUnit) }
      ?? presenter.number(stop.quantityLitres / presenter.litresPerUnit)
    photoFields.price = presenter.decimal(stop.pricePerLitre * presenter.decimalLitresPerUnit)
    odometer = presenter.number(stop.odometerMetres.map { $0 / presenter.metresPerUnit })
    photoFields.recordedAt = stop.recordedAt
    placeName = stop.placeName ?? ""
    countryName = stop.countryName ?? ""
    photoFields.latitude = presenter.number(stop.latitude)
    photoFields.longitude = presenter.number(stop.longitude)
    temperature = presenter.number(stop.temperatureCelsius)
    weather = stop.weatherCondition ?? ""
  }

  // MARK: - Actions

  func isValid(using presenter: FuelStopPresenter) -> Bool {
    guard photoFields.isValid(using: presenter) else { return false }
    guard odometer.isEmpty || presenter.odometerMetres(odometer) != nil else { return false }
    return temperature.isEmpty || presenter.parse(temperature) != nil
  }

  func hasMetadataChanges(from original: Self) -> Bool {
    photoFields.recordedAt != original.photoFields.recordedAt || placeName != original.placeName
      || countryName != original.countryName || hasCoordinateChanges(from: original)
      || temperature != original.temperature || weather != original.weather
  }

  func hasUnitChange(from original: Self) -> Bool {
    (fuelKind == .electricity) != (original.fuelKind == .electricity)
  }

  func apply(to stop: FuelStop, original: Self, using presenter: FuelStopPresenter) {
    if let fuelKind, fuelKind != original.fuelKind || stop.fuelKind == nil {
      stop.fuelKind = fuelKind
    }
    if octane != original.octane || stop.octane == nil {
      stop.octane = octane
    }
    var presenter = presenter
    presenter.fuelKind = fuelKind
    let changedUnit = hasUnitChange(from: original)
    if changedUnit || photoFields.quantity != original.photoFields.quantity, let amount = presenter.parsePrice(photoFields.quantity) {
      let litres = amount * presenter.decimalLitresPerUnit
      stop.exactQuantityLitres = litres
      stop.quantityLitres = NSDecimalNumber(decimal: litres).doubleValue
    }
    if changedUnit || photoFields.price != original.photoFields.price, let amount = presenter.parsePrice(photoFields.price) {
      stop.pricePerLitre = amount / presenter.decimalLitresPerUnit
    }
    if odometer != original.odometer {
      stop.odometerMetres = presenter.odometerMetres(odometer)
      stop.odometerRequestedAt = nil
      stop.odometerAdapterID = nil
    }
    applyMetadata(to: stop, original: original, using: presenter)
  }

  private func hasCoordinateChanges(from original: Self) -> Bool {
    photoFields.latitude != original.photoFields.latitude || photoFields.longitude != original.photoFields.longitude
  }

  private func applyMetadata(to stop: FuelStop, original: Self, using presenter: FuelStopPresenter) {
    if photoFields.recordedAt != original.photoFields.recordedAt { stop.recordedAt = photoFields.recordedAt }
    let coordinatesChanged = hasCoordinateChanges(from: original)
    if placeName != original.placeName {
      let name = placeName.trimmingCharacters(in: .whitespacesAndNewlines)
      stop.placeName = name.isEmpty ? nil : name
    } else if coordinatesChanged {
      stop.placeName = nil
    }
    if countryName != original.countryName {
      let country = countryName.trimmingCharacters(in: .whitespacesAndNewlines)
      stop.countryName = country.isEmpty ? nil : country
    } else if coordinatesChanged {
      stop.countryName = nil
    }
    if photoFields.latitude != original.photoFields.latitude { stop.latitude = presenter.parse(photoFields.latitude) }
    if photoFields.longitude != original.photoFields.longitude { stop.longitude = presenter.parse(photoFields.longitude) }
    if temperature != original.temperature { stop.temperatureCelsius = presenter.parse(temperature) }
    if weather != original.weather { stop.weatherCondition = weather.isEmpty ? nil : weather }
  }
}
