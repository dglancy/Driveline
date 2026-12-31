//
//  FuelPhotoShareView.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI

struct FuelPhotoShareView: View {
  @State private var fields = FuelPhotoFields()
  @State private var fuelKind: FuelKind? = .e10Petrol
  @State private var octane: FuelOctane? = .ron95
  @State private var odometer = ""
  @State private var originalPhoto: Data?
  @State private var scan: PumpPhotoScan?
  @State private var failedToLoad = false
  @State private var failedToSave = false
  @State private var importID = UUID()

  let load: @MainActor () async throws -> Data
  let finish: (Bool) -> Void

  @Environment(\.locale) private var locale

  private var presenter: FuelStopPresenter {
    FuelStopPresenter(
      locale: locale, currencyCode: fields.currencyCode ?? locale.currency?.identifier ?? "EUR",
      inputVolume: fields.inputVolume
    )
  }

  private var canSave: Bool {
    scan != nil && fields.isValid(using: presenter)
      && (odometer.isEmpty || presenter.odometerMetres(odometer) != nil)
  }

  var body: some View {
    NavigationStack {
      Group {
        if failedToLoad {
          ContentUnavailableView("Unable to Read Photo", systemImage: "photo")
        } else {
          Form {
            Section {
              FuelStopEntryFields(
                fuelKind: $fuelKind, octane: $octane, fields: $fields, odometer: $odometer, presenter: presenter
              )
            }
            if scan != nil {
              Section {
                FuelPhotoMetadataFields(fields: $fields, showsCoordinates: false, dateSymbol: "calendar.badge.clock")
              }
            }
            FuelStopPhotoSection(isScanning: scan == nil, thumbnail: scan?.image, originalPhoto: originalPhoto)
          }
        }
      }
      .navigationTitle("Log Fuel Stop")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { finish(false) } }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save", action: save).disabled(!canSave)
        }
      }
      .alert("Unable to Save Fuel Stop", isPresented: $failedToSave) {
        Button("OK", role: .cancel) {}
      }
      .task {
        do {
          let data = try await load()
          let result = try await PumpPhotoScanner.scan(data)
          try Task.checkCancellation()
          fields.apply(result, historical: true, using: presenter)
          originalPhoto = data
          scan = result
        } catch {
          if !Task.isCancelled { failedToLoad = true }
        }
      }
    }
  }

  private func save() {
    guard let scan, canSave, let amounts = fields.amounts(using: presenter) else { return }
    guard let inbox = FuelPhotoInbox.shared else {
      failedToSave = true
      return
    }
    let coordinate = fields.coordinate(using: presenter)
    var entry = FuelPhotoImport(
      id: importID,
      recordedAt: fields.recordedAt,
      quantityLitres: amounts.litres,
      pricePerLitre: amounts.pricePerLitre,
      currencyCode: presenter.currencyCode,
      latitude: coordinate?.latitude,
      longitude: coordinate?.longitude,
      image: scan.image,
      fuelKindRawValue: fuelKind?.rawValue,
      octaneRawValue: octane?.rawValue,
      odometerMetres: presenter.odometerMetres(odometer)
    )
    entry.exactQuantityLitres = presenter.parsePrice(fields.quantity).map { $0 * presenter.decimalLitresPerUnit }
    entry.localTotal = fields.localTotal(using: presenter)
    entry.reading = scan.reading
    entry.needsCurrencyDetection = scan.reading?.currencyCode == nil && coordinate != nil
    do {
      try inbox.enqueue(entry)
      finish(true)
    } catch {
      failedToSave = true
    }
  }
}
