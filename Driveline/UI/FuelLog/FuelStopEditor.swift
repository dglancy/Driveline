//
//  FuelStopEditor.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreLocation
import SwiftData
import SwiftUI

struct FuelStopEditor: View {

  // MARK: - Properties

  @Environment(\.dismiss) private var dismiss
  @Environment(\.modelContext) private var modelContext
  @Environment(FuelLogService.self) private var fuelLogService
  @State private var draft: FuelStopDraft
  @State private var original: FuelStopDraft
  @State private var locationTask: Task<CLLocation?, Never>?
  @State private var photoState = FuelStopPhotoState()
  @State private var cameraRequest = FuelStopCameraRequest.idle
  @State private var didSave = false
  private let stop: FuelStop?
  private let driveID: UUID?
  private let defaultPresenter: FuelStopPresenter

  private var presenter: FuelStopPresenter {
    FuelStopPresenter(locale: defaultPresenter.locale, currencyCode: draft.photoFields.currencyCode ?? defaultPresenter.currencyCode)
  }

  // MARK: - Lifecycle

  init(stop: FuelStop? = nil, driveID: UUID? = nil, locale: Locale = .current) {
    self.stop = stop
    self.driveID = driveID
    let presenter = FuelStopPresenter(locale: locale, currencyCode: stop?.currencyCode ?? locale.currency?.identifier ?? "USD")
    defaultPresenter = presenter
    let preferences = UserPreferences()
    let draft = FuelStopDraft(
      stop: stop, presenter: presenter,
      defaultFuelKind: preferences.defaultFuelKind, defaultOctane: preferences.defaultFuelOctane
    )
    _original = State(initialValue: draft)
    _draft = State(initialValue: draft)
  }

  // MARK: - Body

  var body: some View {
    Form {
      Section {
        Picker(selection: $draft.fuelKind) {
          if original.fuelKind == nil {
            Text(FuelStopPresenter.fuelKindName(nil)).tag(nil as FuelKind?)
          }
          ForEach(FuelKind.allCases, id: \.self) { kind in
            Text(FuelStopPresenter.fuelKindName(kind)).tag(Optional(kind))
          }
        } label: {
          FuelPhotoFieldLabel(title: "Fuel Type", symbol: newStopSymbol(.fuelType))
        }
        FuelOctanePicker(
          selection: $draft.octane, includesUnrecorded: original.octane == nil, symbol: newStopSymbol(.octane)
        )
        FuelPhotoAmountFields(
          fields: $draft.photoFields, presenter: presenter,
          quantitySymbol: newStopSymbol(.fuelQuantity), priceSymbol: newStopSymbol(.pricePerUnit)
        )
        numberField("Odometer", unit: presenter.odometerUnit, text: $draft.odometer, symbol: newStopSymbol(.odometer))
      }
      if stop != nil || photoState.isHistorical {
        Section {
          FuelPhotoMetadataFields(
            fields: $draft.photoFields, showsCoordinates: stop != nil, dateSymbol: newStopSymbol(.dateAndTime)
          )
          if stop != nil { TextField("Location", text: $draft.placeName) }
        }
      }
      if stop == nil {
        FuelStopPhotoSection(
          isScanning: photoState.isScanning,
          thumbnail: photoState.image,
          originalPhoto: photoState.originalPhoto
        )
      }
      if stop != nil {
        Section("Weather") {
          TextField("Conditions", text: $draft.weather)
          numberField("Temperature", unit: "°C", text: $draft.temperature, keyboard: .numbersAndPunctuation)
        }
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if stop == nil {
        FuelStopPhotoControls(cameraRequest: $cameraRequest, photoState: photoState, apply: applyPhotoScan)
      }
    }
    .modifier(FuelStopPhotoPresentation(
      cameraRequest: $cameraRequest, photoState: photoState, apply: applyPhotoScan
    ))
    .navigationTitle(stop == nil ? "Log Fuel Stop" : "Edit Fuel Stop")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) { Button.cancel { dismiss() } }
      ToolbarItem(placement: .confirmationAction) {
        Button("Save", action: save).disabled(photoState.isScanning || !draft.isValid(using: presenter))
      }
    }
    .onAppear {
      if stop == nil, locationTask == nil {
        locationTask = Task { await fuelLogService.captureLocation() }
      }
    }
    .onDisappear {
      photoState.cancel()
      if !didSave { locationTask?.cancel() }
    }
  }

  // MARK: - Private

  private func newStopSymbol(_ field: FuelStopDetailField) -> String? {
    stop == nil ? field.rawValue : nil
  }

  private func numberField(
    _ title: LocalizedStringKey, unit: String, text: Binding<String>,
    keyboard: UIKeyboardType = .decimalPad, symbol: String? = nil
  ) -> some View {
    HStack {
      if let symbol { FuelPhotoFieldIcon(symbol: symbol) }
      TextField(title, text: text).keyboardType(keyboard)
      Text(unit).foregroundStyle(.secondary)
    }
  }

  private func applyPhotoScan(_ scan: PumpPhotoScan, historical: Bool) {
    if !historical {
      draft.photoFields.recordedAt = .now
      draft.photoFields.latitude = ""
      draft.photoFields.longitude = ""
    }
    draft.photoFields.apply(scan, historical: historical, using: presenter)
  }

  private func save() {
    guard draft.isValid(using: presenter) else { return }
    let entry = stop ?? FuelStop(recordedAt: draft.photoFields.recordedAt, driveID: driveID, currencyCode: presenter.currencyCode)
    draft.apply(to: entry, original: original, using: presenter)
    if stop == nil {
      entry.pumpPhoto = photoState.image
      if photoState.isHistorical {
        locationTask?.cancel()
        modelContext.insert(entry)
        guard modelContext.saveChanges("log fuel stop from photo") else {
          modelContext.delete(entry)
          return
        }
      } else {
        if locationTask?.isCancelled != false {
          locationTask = Task { await fuelLogService.captureLocation() }
        }
        let requestID = UUID()
        entry.metadataRequestID = requestID
        fuelLogService.requestOdometer(for: entry)
        modelContext.insert(entry)
        modelContext.saveChanges("log fuel stop")
        Task { await fuelLogService.enrich(entry, requestID: requestID, locationTask: locationTask) }
        Task { await fuelLogService.fillPendingOdometer() }
      }
    } else {
      if draft.hasMetadataChanges(from: original) { entry.metadataRequestID = nil }
      modelContext.saveChanges("edit fuel stop")
    }
    didSave = true
    dismiss()
  }
}

private struct FuelOctanePicker: View {
  @Binding var selection: FuelOctane?
  let includesUnrecorded: Bool
  let symbol: String?

  var body: some View {
    Picker(selection: $selection) {
      if includesUnrecorded {
        Text(FuelStopPresenter.octaneName(nil)).tag(nil as FuelOctane?)
      }
      ForEach(FuelOctane.allCases, id: \.self) { octane in
        Text(FuelStopPresenter.octaneName(octane)).tag(Optional(octane))
      }
    } label: {
      FuelPhotoFieldLabel(title: "Octane", symbol: symbol)
    }
  }
}
