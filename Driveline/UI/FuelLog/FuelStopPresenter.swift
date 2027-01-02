//
//  FuelStopPresenter.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation

struct FuelStopPresenter {

  // MARK: - Properties

  let locale: Locale
  let currencyCode: String
  var inputVolume: PumpReading.Volume?
  var fuelKind: FuelKind?

  var volumeUnit: UnitVolume {
    switch inputVolume {
    case .imperialGallons: .imperialGallons
    case .gallons: .gallons
    case .litres: .liters
    case nil: locale.measurementSystem == .us ? .gallons : .liters
    }
  }
  var distanceUnit: UnitLength { locale.measurementSystem == .metric ? .kilometers : .miles }
  var decimalLitresPerUnit: Decimal {
    guard fuelKind != .electricity else { return 1 }
    return inputVolume?.decimalLitres ?? (volumeUnit == .gallons ? PumpReading.Volume.gallons.decimalLitres : 1)
  }
  var litresPerUnit: Double { NSDecimalNumber(decimal: decimalLitresPerUnit).doubleValue }
  var metresPerUnit: Double { Measurement(value: 1, unit: distanceUnit).converted(to: .meters).value }

  var quantityUnit: String { fuelKind == .electricity ? "kWh" : inputVolume?.rawValue ?? volumeUnit.symbol }
  var priceUnit: String { "\(currencyCode)/\(quantityUnit)" }
  var odometerUnit: String { distanceUnit.symbol }

  var fuelKindLabel: String {
    var name = Self.fuelKindName(fuelKind)
    name.locale = locale
    return String(localized: name)
  }

  // MARK: - Formatting

  static func fuelKindName(_ fuelKind: FuelKind?) -> LocalizedStringResource {
    switch fuelKind {
    case .e10Petrol: "E10 Petrol"
    case .e5Petrol: "E5 Petrol"
    case .e0Petrol: "E0 Petrol"
    case .diesel: "Diesel"
    case .biodiesel: "Bio-Diesel"
    case .electricity: "Electricity"
    case nil: "Not Recorded"
    }
  }

  static func octaneName(_ octane: FuelOctane?) -> LocalizedStringResource {
    guard let octane else { return "Not Recorded" }
    return "\(octane.rawValue) Octane (\(octane.ratingSystem.rawValue))"
  }

  func odometerMetres(_ text: String) -> Double? {
    guard let value = parse(text), value >= 0 else { return nil }
    let metres = value * metresPerUnit
    return metres.isFinite ? metres : nil
  }

  func number(_ value: Double?) -> String {
    guard let value else { return "" }
    return value.formatted(.number.precision(.fractionLength(0...10)).locale(locale))
  }

  func decimal(_ value: Decimal) -> String {
    value.formatted(.number.precision(.fractionLength(0...10)).locale(locale))
  }

  func date(_ value: Date) -> String {
    value.formatted(.dateTime.year().month().day().hour().minute().locale(locale))
  }

  func quantity(_ litres: Double) -> String {
    if fuelKind == .electricity { return "\(number(litres)) \(quantityUnit)" }
    return Measurement(value: litres / litresPerUnit, unit: volumeUnit)
      .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(locale))
  }

  func price(_ perLitre: Decimal) -> String {
    let price = perLitre * decimalLitresPerUnit
    let formatted = price.formatted(.currency(code: currencyCode).precision(.fractionLength(2...4)).locale(locale))
    return "\(formatted) / \(quantityUnit)"
  }

  func money(_ amount: Decimal, code: String? = nil) -> String {
    amount.formatted(.currency(code: code ?? currencyCode).locale(locale))
  }

  func exchangeRate(_ rate: Decimal) -> String {
    rate.formatted(.number.precision(.fractionLength(0...38)).locale(locale))
  }

  func rateDate(_ day: String) -> String {
    let parseStyle = Date.ISO8601FormatStyle().year().month().day().dateSeparator(.dash)
    guard let date = try? parseStyle.parse(day) else { return day }
    let style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, timeZone: .gmt)
    return style.format(date)
  }

  func totalCost(litres: Double, perLitre: Decimal, observedTotal: Decimal? = nil) -> String {
    money(observedTotal ?? Decimal(litres) * perLitre)
  }

  func odometer(_ metres: Double?) -> String? {
    guard let metres else { return nil }
    return Measurement(value: metres, unit: UnitLength.meters).localizedOdometerString(locale: locale)
  }

  func temperature(_ celsius: Double?) -> String? {
    guard let celsius else { return nil }
    return Measurement(value: celsius, unit: UnitTemperature.celsius)
      .localizedWeatherTemperature(locale: locale)
  }

  func parse(_ text: String) -> Double? {
    guard let value = try? FloatingPointParseStrategy(format: FloatingPointFormatStyle<Double>(locale: locale), lenient: false).parse(text), value.isFinite else { return nil }
    return value
  }

  func parsePrice(_ text: String) -> Decimal? {
    try? Decimal.ParseStrategy(format: Decimal.FormatStyle(locale: locale), lenient: false).parse(text)
  }
}
