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
  private(set) var reading: PumpReading?
  private(set) var suggestedLitres: Decimal?
  var recordedAt = Date.now
  var latitude = ""
  var longitude = ""

  var inputVolume: PumpReading.Volume? { reading?.quantityUnit ?? reading?.priceUnit ?? (suggestedLitres == nil ? nil : .litres) }
  var needsReview: Bool { reading?.needsReview == true || suggestedLitres != nil }

  mutating func clearReading(using presenter: FuelStopPresenter) {
    if let reading {
      let factor = inputVolume?.decimalLitres ?? presenter.decimalLitresPerUnit
      let previous = reading.decimalAmounts(litresPerUnit: factor)
      if quantity == presenter.decimal(previous.quantity) { quantity = "" }
      if price == presenter.decimal(previous.price) { price = "" }
    }
    if let suggestedLitres, quantity == presenter.decimal(suggestedLitres) { quantity = "" }
    suggestedLitres = nil
    reading = nil
    currencyCode = nil
  }

  mutating func apply(_ scan: PumpPhotoScan, historical: Bool, using presenter: FuelStopPresenter) {
    clearReading(using: presenter)
    if historical {
      recordedAt = scan.metadata.recordedAt ?? .now
      latitude = presenter.number(scan.metadata.latitude)
      longitude = presenter.number(scan.metadata.longitude)
    }
    guard presenter.fuelKind != .electricity else { return }
    suggestedLitres = scan.suggestedLitres
    if let suggestedLitres, quantity.isEmpty, price.isEmpty {
      quantity = presenter.decimal(suggestedLitres)
    } else {
      suggestedLitres = nil
    }
    currencyCode = scan.reading?.currencyCode
    reading = scan.reading
    if let reading {
      let factor = inputVolume?.decimalLitres ?? presenter.decimalLitresPerUnit
      let amounts = reading.decimalAmounts(litresPerUnit: factor)
      quantity = presenter.decimal(amounts.quantity)
      price = presenter.decimal(amounts.price)
    }
  }

  func localTotal(using presenter: FuelStopPresenter) -> Decimal? {
    guard let quantity = presenter.parsePrice(quantity), quantity > 0,
          let price = presenter.parsePrice(price), price > 0 else { return nil }
    if let reading, let observed = reading.observedTotal, reading.matchesSaleTotal(observed) {
      let amounts = reading.decimalAmounts(litresPerUnit: inputVolume?.decimalLitres ?? presenter.decimalLitresPerUnit)
      if quantity == amounts.quantity && price == amounts.price { return observed }
    }
    let total = quantity * price
    return total.isNaN ? nil : total
  }

  func amounts(using presenter: FuelStopPresenter) -> (litres: Double, pricePerLitre: Decimal)? {
    guard let quantity = presenter.parsePrice(quantity), quantity > 0,
          let price = presenter.parsePrice(price), price > 0 else { return nil }
    let litres = NSDecimalNumber(decimal: quantity * presenter.decimalLitresPerUnit).doubleValue
    let pricePerLitre = price / presenter.decimalLitresPerUnit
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
      reviewIcon
    }
    HStack {
      if let priceSymbol { FuelPhotoFieldIcon(symbol: priceSymbol) }
      TextField("Price per Unit", text: $fields.price).keyboardType(.decimalPad)
      Text(presenter.priceUnit).foregroundStyle(.secondary)
      reviewIcon
    }
  }

  @ViewBuilder
  private var reviewIcon: some View {
    if fields.needsReview {
      Image(systemName: "exclamationmark.circle")
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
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
  @State private var preview: (data: Data, image: UIImage?)?
  let data: Data

  var body: some View {
    ZStack {
      if preview?.data != data {
        ProgressView()
          .frame(maxWidth: .infinity, minHeight: 88)
      } else if let image = preview?.image {
        Image(uiImage: image)
          .resizable()
          .scaledToFit()
          .accessibilityLabel("Pump Photo")
      }
    }
    .task(id: data) {
      guard preview?.data != data else { return }
      let pixels = await PumpPhotoScanner.preview(data)
      guard !Task.isCancelled else { return }
      preview = (data, pixels.map { UIImage(cgImage: $0) })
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
