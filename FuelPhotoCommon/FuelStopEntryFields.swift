//
//  FuelStopEntryFields.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI

struct FuelStopEntryFields: View {
  @Binding var fuelKind: FuelKind?
  @Binding var octane: FuelOctane?
  @Binding var fields: FuelPhotoFields
  @Binding var odometer: String
  let presenter: FuelStopPresenter
  let octaneRatingMethods: OctaneRatingMethods
  var includesUnrecordedKind = false
  var includesUnrecordedOctane = false
  var showsIcons = true

  var body: some View {
    Picker(selection: $fuelKind) {
      if includesUnrecordedKind {
        Text(FuelStopPresenter.fuelKindName(nil)).tag(nil as FuelKind?)
      }
      ForEach(FuelKind.allCases, id: \.self) { kind in
        Text(FuelStopPresenter.fuelKindName(kind)).tag(Optional(kind))
      }
    } label: {
      FuelPhotoFieldLabel(title: "Fuel Type", symbol: showsIcons ? "fuelpump" : nil)
    }
    .onChange(of: fuelKind) {
      if fuelKind == .electricity {
        octane = nil
        fields.clearReading(using: presenter)
      }
    }
    if fuelKind != .electricity {
      FuelOctanePicker(
        selection: $octane, grades: octaneRatingMethods.grades,
        includesUnrecorded: includesUnrecordedOctane || octane == nil,
        symbol: showsIcons ? "flame" : nil
      )
    }
    FuelPhotoAmountFields(
      fields: $fields, presenter: presenter,
      quantitySymbol: showsIcons ? "drop" : nil, priceSymbol: showsIcons ? "tag" : nil
    )
    HStack {
      if showsIcons { FuelPhotoFieldIcon(symbol: "gauge") }
      TextField("Odometer", text: $odometer).keyboardType(.decimalPad)
      Text(presenter.odometerUnit).foregroundStyle(.secondary)
    }
  }
}

private struct FuelOctanePicker: View {
  @Binding var selection: FuelOctane?
  let grades: [FuelOctane]
  let includesUnrecorded: Bool
  let symbol: String?

  var body: some View {
    if let current = selection, !grades.contains(current) {
      LabeledContent {
        Menu {
          ForEach(grades, id: \.self) { grade in
            Button(FuelStopPresenter.octaneName(grade)) { selection = grade }
          }
        } label: {
          Text(FuelStopPresenter.octaneName(current))
        }
      } label: {
        label
      }
    } else {
      Picker(selection: $selection) {
        if includesUnrecorded {
          Text(FuelStopPresenter.octaneName(nil)).tag(nil as FuelOctane?)
        }
        ForEach(grades, id: \.self) { octane in
          Text(FuelStopPresenter.octaneName(octane)).tag(Optional(octane))
        }
      } label: {
        label
      }
    }
  }

  private var label: some View {
    FuelPhotoFieldLabel(title: "Octane", symbol: symbol)
  }
}
