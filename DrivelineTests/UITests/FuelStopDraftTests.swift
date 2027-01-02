//
//  FuelStopDraftTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation
import Testing

@testable import Driveline

@MainActor
struct FuelStopDraftTests {

  @Test(arguments: ["EUR", "GBP"])
  func homeTotalTitleIncludesCurrencyCode(code: String) {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "USD")
    #expect(presenter.homeTotalTitle(code: code).contains(code))
  }

  @Test(arguments: FuelKind.allCases)
  func savesDefaultFuelKindWhenSelectionIsUntouched(kind: FuelKind) {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    let draft = FuelStopDraft(stop: nil, presenter: presenter, defaultFuelKind: kind)

    #expect(draft.fuelKind == kind)
    draft.apply(to: stop, original: draft, using: presenter)
    #expect(stop.fuelKind == kind)
    #expect(stop.octane == (kind == .electricity ? nil : .ron95))
  }

  @Test(arguments: ["en_US", "en_IE", "de_DE", "fr_FR"])
  func electricityUsesKilowattHoursAndSelectedCurrency(region: String) {
    let presenter = FuelStopPresenter(
      locale: Locale(identifier: region), currencyCode: "CHF", inputVolume: .gallons, fuelKind: .electricity
    )
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "CHF")
    let original = FuelStopDraft(stop: nil, presenter: presenter, defaultFuelKind: .electricity)
    var draft = original
    draft.photoFields.quantity = presenter.decimal(25)
    draft.photoFields.price = presenter.decimal(Decimal(42) / 100)
    #expect(draft.octane == nil)
    #expect(presenter.quantityUnit == "kWh")
    #expect(presenter.priceUnit == "CHF/kWh")
    #expect(presenter.quantity(25).hasSuffix("kWh"))
    #expect(presenter.price(1).hasSuffix("/ kWh"))
    #expect(draft.photoFields.localTotal(using: presenter) == Decimal(105) / 10)
    draft.apply(to: stop, original: original, using: presenter)
    #expect(stop.quantityLitres == 25)
    #expect(stop.pricePerLitre == Decimal(42) / 100)
    let edit = FuelStopDraft(stop: stop, presenter: presenter)
    #expect(edit.photoFields.quantity == draft.photoFields.quantity)
    #expect(edit.photoFields.price == draft.photoFields.price)
  }

  @Test func switchingFromGallonsRewritesUnchangedAmountsAndClearsOctane() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_US"), currencyCode: "USD")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "USD")
    stop.fuelKind = .e10Petrol
    stop.octane = .ron95
    stop.exactQuantityLitres = 10 * presenter.decimalLitresPerUnit
    stop.pricePerLitre = 3 / presenter.decimalLitresPerUnit
    stop.pumpReadingData = Data([1])
    let original = FuelStopDraft(stop: stop, presenter: presenter)
    var draft = original
    draft.fuelKind = .electricity
    draft.apply(to: stop, original: original, using: presenter)
    #expect(stop.octaneRawValue == nil)
    #expect(stop.pumpReadingData == nil)
    #expect(stop.exactQuantityLitres == 10)
    #expect(stop.pricePerLitre == 3)
    #expect(FuelStopDraft(stop: stop, presenter: presenter).photoFields.quantity == "10")
  }

  @Test func savesOverrideAndUsesItWhenEditing() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    let newDraft = FuelStopDraft(stop: nil, presenter: presenter, defaultFuelKind: .e10Petrol)
    var draft = newDraft
    draft.fuelKind = .diesel
    draft.apply(to: stop, original: newDraft, using: presenter)

    let editDraft = FuelStopDraft(stop: stop, presenter: presenter, defaultFuelKind: .e5Petrol)
    #expect(editDraft.fuelKind == .diesel)
    draft = editDraft
    draft.fuelKind = .biodiesel
    draft.apply(to: stop, original: editDraft, using: presenter)
    #expect(stop.fuelKind == .biodiesel)
    #expect(!draft.hasMetadataChanges(from: editDraft))
  }

  @Test func legacyStopRetainsMissingFuelKindUntilSelected() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    let original = FuelStopDraft(stop: stop, presenter: presenter, defaultFuelKind: .diesel)
    #expect(original.fuelKind == nil)
    original.apply(to: stop, original: original, using: presenter)
    #expect(stop.fuelKind == nil)

    var draft = original
    draft.fuelKind = .e0Petrol
    draft.apply(to: stop, original: original, using: presenter)
    #expect(stop.fuelKind == .e0Petrol)
  }

  @Test func editingPreservesOctaneOutsidePreferredMethods() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    stop.octane = .ron98
    let draft = FuelStopDraft(stop: stop, presenter: presenter, defaultOctane: .aki87)
    #expect(draft.octane == .ron98)
    draft.apply(to: stop, original: draft, using: presenter)
    #expect(stop.octane == .ron98)
  }

  @Test func octaneOptionsListRONBeforeAKI() {
    let ron = ["95", "97", "98", "99", "100", "102"]
    let aki = ["85", "87", "88", "89", "90", "91", "92", "93", "94"]
    let grades = FuelOctane.allCases
    #expect(grades.map(\.rawValue) == ron + aki)
    let labels = grades.map { grade in
      var label = FuelStopPresenter.octaneName(grade)
      label.locale = Locale(identifier: "en")
      return String(localized: label)
    }
    let expected = ron.map { "\($0) Octane (RON)" } + aki.map { "\($0) Octane (AKI)" }
    #expect(labels == expected)
  }

  @Test(arguments: FuelOctane.allCases)
  func savesDefaultOctaneWhenSelectionIsUntouched(octane: FuelOctane) {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    let draft = FuelStopDraft(stop: nil, presenter: presenter, defaultOctane: octane)

    #expect(draft.octane == octane)
    draft.apply(to: stop, original: draft, using: presenter)
    #expect(stop.octane == octane)
  }

  @Test func savesOctaneOverrideAndLoadsItForEditing() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    let original = FuelStopDraft(stop: nil, presenter: presenter)
    var draft = original
    draft.octane = .ron98
    draft.apply(to: stop, original: original, using: presenter)

    let editDraft = FuelStopDraft(stop: stop, presenter: presenter, defaultOctane: .ron102)
    #expect(editDraft.octane == .ron98)
    draft = editDraft
    draft.octane = .ron100
    draft.apply(to: stop, original: editDraft, using: presenter)
    #expect(stop.octane == .ron100)
  }

  @Test func legacyStopRetainsMissingOctaneUntilSelected() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    let original = FuelStopDraft(stop: stop, presenter: presenter, defaultOctane: .ron99)
    #expect(original.octane == nil)
    original.apply(to: stop, original: original, using: presenter)
    #expect(stop.octane == nil)

    var draft = original
    draft.octane = .ron97
    draft.apply(to: stop, original: original, using: presenter)
    #expect(stop.octane == .ron97)
  }

  @Test func storesRegionalQuantityPriceAndOdometerInCanonicalUnits() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_US"), currencyCode: "USD")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "USD")
    let original = FuelStopDraft(stop: nil, presenter: presenter)
    var draft = original
    draft.photoFields.quantity = "10"
    draft.photoFields.price = "3.199"
    draft.odometer = "100"
    #expect(draft.isValid(using: presenter))

    draft.apply(to: stop, original: original, using: presenter)
    #expect(abs(stop.quantityLitres - 37.8541) < 0.001)
    #expect(abs((stop.odometerMetres ?? 0) - 160_934.4) < 0.01)
    #expect(presenter.decimal(stop.pricePerLitre * Decimal(presenter.litresPerUnit)) == "3.199")
  }

  @Test func acceptsRegionalDecimalsAndRejectsInvalidInput() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "de_DE"), currencyCode: "EUR")
    var draft = FuelStopDraft(stop: nil, presenter: presenter)
    draft.photoFields.quantity = "25,5"
    draft.photoFields.price = "1,739"
    #expect(draft.isValid(using: presenter))

    draft.odometer = "-1"
    #expect(!draft.isValid(using: presenter))
    draft.odometer = ""
    draft.photoFields.latitude = "53,1"
    #expect(!draft.isValid(using: presenter))
    draft.photoFields.longitude = "-6,2"
    #expect(draft.isValid(using: presenter))
    draft.photoFields.price = "0"
    #expect(!draft.isValid(using: presenter))
  }

  @Test func newDraftSavesCoordinatesFromPhotoMetadata() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let original = FuelStopDraft(stop: nil, presenter: presenter)
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    var draft = original
    draft.photoFields.latitude = presenter.number(53.1)
    draft.photoFields.longitude = presenter.number(-6.2)

    draft.apply(to: stop, original: original, using: presenter)

    #expect(stop.latitude == 53.1)
    #expect(stop.longitude == -6.2)
  }

  @Test func appliesMetadataEditsAndPreservesUnchangedCoordinates() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    stop.placeName = "Old station"
    stop.latitude = 53.1
    stop.longitude = -6.2
    stop.weatherCondition = "Clear"
    let original = FuelStopDraft(stop: stop, presenter: presenter)
    var draft = original
    draft.placeName = "New station"
    draft.countryName = " Ireland "
    draft.temperature = presenter.number(12)
    draft.weather = ""

    #expect(draft.hasMetadataChanges(from: original))
    draft.apply(to: stop, original: original, using: presenter)

    #expect(stop.placeName == "New station")
    #expect(stop.countryName == "Ireland")
    #expect(stop.locationName == "New station, Ireland")
    #expect(stop.temperatureCelsius == 12)
    #expect(stop.weatherCondition == nil)
    #expect(stop.latitude == 53.1)
    #expect(stop.longitude == -6.2)
  }

  @Test func movingCoordinatesClearsOldLocationAndCountry() {
    let presenter = FuelStopPresenter(locale: Locale(identifier: "en_IE"), currencyCode: "EUR")
    let stop = FuelStop(recordedAt: .now, driveID: nil, currencyCode: "EUR")
    stop.placeName = "Dublin, Ireland"
    stop.countryName = "Ireland"
    stop.latitude = 53.1
    stop.longitude = -6.2
    #expect(stop.locationName == "Dublin, Ireland")

    let original = FuelStopDraft(stop: stop, presenter: presenter)
    var draft = original
    draft.photoFields.latitude = "51.5"
    draft.apply(to: stop, original: original, using: presenter)

    #expect(stop.placeName == nil)
    #expect(stop.countryName == nil)
    #expect(stop.locationName == nil)
  }

  @Test(arguments: ["en_IE", "en_US"])
  func totalCostUsesStoredPriceAndQuantity(localeIdentifier: String) {
    let locale = Locale(identifier: localeIdentifier)
    let presenter = FuelStopPresenter(locale: locale, currencyCode: "EUR")
    let price = Decimal(1_739) / 1_000
    let expected = (Decimal(46_452) / 1_000).formatted(.currency(code: "EUR").locale(locale))
    #expect(presenter.totalCost(litres: 26.712, perLitre: price) == expected)
  }

  @Test func formatsFuelLogQuantityAndTotalCostInLitresAndEuros() {
    let locale = Locale(identifier: "en_IE")
    let presenter = FuelStopPresenter(locale: locale, currencyCode: "EUR")
    let quantity = Measurement(value: 40, unit: UnitVolume.liters)
    let price = Decimal(1_739) / 1_000

    #expect(presenter.quantity(quantity.value) == quantity.formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(locale)))
    #expect(presenter.totalCost(litres: quantity.value, perLitre: price) == (Decimal(6_956) / 100).formatted(.currency(code: "EUR").locale(locale)))
  }

  @Test(arguments: ["en_IE", "en_US"])
  func weatherTemperatureRoundsAfterConvertingToRegionalUnits(localeIdentifier: String) {
    let locale = Locale(identifier: localeIdentifier)
    let presenter = FuelStopPresenter(locale: locale, currencyCode: "EUR")
    let expected = locale.measurementSystem == .us
      ? Measurement(value: 51, unit: UnitTemperature.fahrenheit)
      : Measurement(value: 11, unit: UnitTemperature.celsius)
    #expect(presenter.temperature(10.6) == expected.formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(locale)))
    #expect(presenter.temperature(nil) == nil)
  }
}
