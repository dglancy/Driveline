//
//  FuelPhotoShareView.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI

struct FuelPhotoShareView: View {
  @State private var fields = FuelPhotoFields()
  @State private var scan: PumpPhotoScan?
  @State private var failedToLoad = false
  @State private var failedToSave = false
  @State private var importID = UUID()

  let load: @MainActor () async throws -> Data
  let finish: (Bool) -> Void

  @Environment(\.locale) private var locale

  private var presenter: FuelStopPresenter {
    FuelStopPresenter(locale: locale, currencyCode: fields.currencyCode ?? locale.currency?.identifier ?? "USD")
  }

  var body: some View {
    NavigationStack {
      Group {
        if let scan {
          Form {
            Section { FuelPhotoAmountFields(fields: $fields, presenter: presenter) }
            Section { FuelPhotoMetadataFields(fields: $fields) }
            Section { FuelPumpPhoto(data: scan.image) }
          }
        } else if failedToLoad {
          ContentUnavailableView("Unable to Read Photo", systemImage: "photo")
        } else {
          ProgressView("Scanning Photo…")
        }
      }
      .navigationTitle("Log Fuel Stop")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { finish(false) } }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save", action: save).disabled(scan == nil || !fields.isValid(using: presenter))
        }
      }
      .alert("Unable to Save Fuel Stop", isPresented: $failedToSave) {
        Button("OK", role: .cancel) {}
      }
      .task {
        do {
          let result = try await PumpPhotoScanner.scan(load())
          try Task.checkCancellation()
          fields.apply(result, historical: true, using: presenter)
          scan = result
        } catch {
          if !Task.isCancelled { failedToLoad = true }
        }
      }
    }
  }

  private func save() {
    guard let scan, fields.isValid(using: presenter), let amounts = fields.amounts(using: presenter) else { return }
    guard let inbox = FuelPhotoInbox.shared else {
      failedToSave = true
      return
    }
    let coordinate = fields.coordinate(using: presenter)
    let entry = FuelPhotoImport(
      id: importID,
      recordedAt: fields.recordedAt,
      quantityLitres: amounts.litres,
      pricePerLitre: amounts.pricePerLitre,
      currencyCode: presenter.currencyCode,
      latitude: coordinate?.latitude,
      longitude: coordinate?.longitude,
      image: scan.image
    )
    do {
      try inbox.enqueue(entry)
      finish(true)
    } catch {
      failedToSave = true
    }
  }
}
