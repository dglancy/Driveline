//
//  FuelPhotoFields.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreLocation
import SwiftUI

struct FuelPhotoFields {
  var quantity = ""
  var price = ""
  private(set) var currencyCode: String?
  var recordedAt = Date.now
  var latitude = ""
  var longitude = ""

  mutating func apply(_ scan: PumpPhotoScan, historical: Bool, using presenter: FuelStopPresenter) {
    if let reading = scan.reading {
      let amounts = reading.converted(litresPerUnit: presenter.litresPerUnit)
      currencyCode = reading.currencyCode
      quantity = presenter.number(amounts.quantity)
      price = presenter.decimal(amounts.price)
    }
    if historical {
      recordedAt = scan.metadata.recordedAt ?? .now
      latitude = presenter.number(scan.metadata.latitude)
      longitude = presenter.number(scan.metadata.longitude)
    }
  }

  func amounts(using presenter: FuelStopPresenter) -> (litres: Double, pricePerLitre: Decimal)? {
    guard let quantity = presenter.parse(quantity), quantity > 0,
          let price = presenter.parsePrice(price), price > 0 else { return nil }
    let litres = quantity * presenter.litresPerUnit
    let pricePerLitre = price / Decimal(presenter.litresPerUnit)
    guard litres.isFinite, pricePerLitre > 0 else { return nil }
    return (litres, pricePerLitre)
  }

  func coordinate(using presenter: FuelStopPresenter) -> CLLocationCoordinate2D? {
    guard let latitude = presenter.parse(latitude), let longitude = presenter.parse(longitude) else { return nil }
    let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    return CLLocationCoordinate2DIsValid(coordinate) ? coordinate : nil
  }

  func isValid(using presenter: FuelStopPresenter) -> Bool {
    amounts(using: presenter) != nil
      && ((latitude.isEmpty && longitude.isEmpty) || coordinate(using: presenter) != nil)
  }
}

struct FuelPhotoAmountFields: View {
  @Binding var fields: FuelPhotoFields
  let presenter: FuelStopPresenter
  var quantitySymbol: String?
  var priceSymbol: String?

  var body: some View {
    HStack {
      if let quantitySymbol { FuelPhotoFieldIcon(symbol: quantitySymbol) }
      TextField("Fuel Quantity", text: $fields.quantity).keyboardType(.decimalPad)
      Text(presenter.quantityUnit).foregroundStyle(.secondary)
    }
    HStack {
      if let priceSymbol { FuelPhotoFieldIcon(symbol: priceSymbol) }
      TextField("Price per Unit", text: $fields.price).keyboardType(.decimalPad)
      Text(presenter.priceUnit).foregroundStyle(.secondary)
    }
  }
}

struct FuelPhotoMetadataFields: View {
  @Binding var fields: FuelPhotoFields
  var showsCoordinates = true
  var dateSymbol: String?

  var body: some View {
    DatePicker(selection: $fields.recordedAt) {
      FuelPhotoFieldLabel(title: "Date and Time", symbol: dateSymbol)
    }
    if showsCoordinates {
      TextField("Latitude", text: $fields.latitude).keyboardType(.numbersAndPunctuation)
      TextField("Longitude", text: $fields.longitude).keyboardType(.numbersAndPunctuation)
    }
  }
}

struct FuelPumpPhoto: View {
  let data: Data

  var body: some View {
    if let image = UIImage(data: data) {
      Image(uiImage: image)
        .resizable()
        .scaledToFit()
        .accessibilityLabel("Pump Photo")
    }
  }
}

struct FuelPhotoFieldLabel: View {
  let title: LocalizedStringResource
  let symbol: String?

  var body: some View {
    if let symbol {
      Label {
        Text(title)
      } icon: {
        FuelPhotoFieldIcon(symbol: symbol)
      }
    } else {
      Text(title)
    }
  }
}

struct FuelPhotoFieldIcon: View {
  @ScaledMetric(relativeTo: .body) private var width = 24
  let symbol: String

  var body: some View {
    Image(systemName: symbol)
      .foregroundStyle(.secondary)
      .frame(width: width)
      .accessibilityHidden(true)
  }
}
