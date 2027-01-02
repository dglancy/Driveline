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

  @State private var detectedCurrency: String?
  @State private var completedCurrencyRequest: FuelCurrencyLocationRequest?
  @State private var selectedCurrency: String?
  @State private var loadedRate: (request: FuelRateRequest, rate: FuelRate)?
  @State private var manualRate = ""
  @AppStorage(UserPreferences.homeCurrencyKey) private var preferredHomeCurrency = UserPreferences.defaultHomeCurrency
  @AppStorage(OctaneRatingMethods.preferenceKey) private var octaneRatingMethods = OctaneRatingMethods.both

  private var homeCurrency: String { stop?.homeCurrencyCode ?? preferredHomeCurrency }

  private var presenter: FuelStopPresenter {
    FuelStopPresenter(
      locale: defaultPresenter.locale,
      currencyCode: selectedCurrency ?? stop?.currencyCode
        ?? draft.photoFields.currencyCode ?? activeDetectedCurrency ?? homeCurrency,
      inputVolume: draft.photoFields.inputVolume, fuelKind: draft.fuelKind
    )
  }

  private var currencyLocationRequest: FuelCurrencyLocationRequest {
    FuelCurrencyLocationRequest(
      historical: photoState.isHistorical,
      latitude: draft.photoFields.latitude,
      longitude: draft.photoFields.longitude
    )
  }

  private var activeDetectedCurrency: String? {
    completedCurrencyRequest == currencyLocationRequest ? detectedCurrency : nil
  }

  private var isResolvingCurrency: Bool {
    stop == nil && completedCurrencyRequest != currencyLocationRequest
      && selectedCurrency == nil && draft.photoFields.currencyCode == nil
  }

  private var rateRequest: FuelRateRequest {
    FuelRateRequest(base: presenter.currencyCode, quote: homeCurrency, date: draft.photoFields.recordedAt)
  }

  private var activeRate: FuelRate? {
    rateRequest.resolve(
      manual: presenter.parsePrice(manualRate),
      usesManualRate: !manualRate.isEmpty,
      automatic: loadedRate?.request == rateRequest ? loadedRate?.rate : nil
    )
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
    if let rate = stop?.fuelRate, rate.source == .manual {
      _manualRate = State(initialValue: presenter.exchangeRate(rate.rate))
    }
  }

  // MARK: - Body

  var body: some View {
    Form {
      Section {
        FuelStopEntryFields(
          fuelKind: $draft.fuelKind, octane: $draft.octane, fields: $draft.photoFields, odometer: $draft.odometer,
          presenter: presenter, octaneRatingMethods: octaneRatingMethods,
          includesUnrecordedKind: original.fuelKind == nil, includesUnrecordedOctane: original.octane == nil,
          showsIcons: stop == nil
        )
        .onChange(of: octaneRatingMethods) {
          guard stop == nil, let grade = draft.octane, !octaneRatingMethods.grades.contains(grade) else { return }
          draft.octane = UserPreferences().defaultFuelOctane
        }
      }
      FuelConversionFields(
        currency: Binding(get: { presenter.currencyCode }, set: { selectedCurrency = $0 }),
        manualRate: $manualRate,
        presenter: presenter,
        total: draft.photoFields.localTotal(using: presenter),
        rate: activeRate,
        homeCurrency: homeCurrency,
        needsReview: draft.photoFields.needsReview
      )
      if stop != nil || photoState.isHistorical {
        Section {
          FuelPhotoMetadataFields(
            fields: $draft.photoFields, showsCoordinates: stop != nil, dateSymbol: newStopSymbol(.dateAndTime)
          )
          if stop != nil {
            TextField("Location", text: $draft.placeName)
            TextField("Country", text: $draft.countryName)
          }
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
        FuelStopPhotoControls(
          cameraRequest: $cameraRequest, photoState: photoState, fuelKind: draft.fuelKind, apply: applyPhotoScan
        )
      }
    }
    .modifier(FuelStopPhotoPresentation(
      cameraRequest: $cameraRequest, photoState: photoState, fuelKind: draft.fuelKind, apply: applyPhotoScan
    ))
    .navigationTitle(stop == nil ? "Log Fuel Stop" : "Edit Fuel Stop")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) { Button.cancel { dismiss() } }
      ToolbarItem(placement: .confirmationAction) {
        Button("Save", action: save).disabled(
          photoState.isScanning || isResolvingCurrency || !draft.isValid(using: presenter)
            || (!manualRate.isEmpty && activeRate == nil)
        )
      }
    }
    .onChange(of: draft.fuelKind) {
      if draft.fuelKind == .electricity { photoState.cancel() }
    }
    .task(id: rateRequest) { await loadRate(rateRequest) }
    .onChange(of: rateRequest) {
      manualRate = ""
    }
    .task(id: currencyLocationRequest) { await detectCurrency(for: currencyLocationRequest) }
    .onDisappear {
      photoState.cancel()
      if !didSave { locationTask?.cancel() }
    }
  }

  // MARK: - Private

  private func loadRate(_ request: FuelRateRequest) async {
    if request.day == FuelExchangeRates.day(original.photoFields.recordedAt),
       let saved = stop?.fuelRate, saved.source != .manual, saved.base == request.base, saved.quote == request.quote {
      loadedRate = (request, saved)
      return
    }
    let rate = await FuelExchangeRates.shared.lookup(
      base: request.base, quote: request.quote, day: request.day == FuelExchangeRates.day(.now) ? nil : request.day
    )
    guard !Task.isCancelled, request == rateRequest else { return }
    loadedRate = rate.map { (request, $0) }
  }

  private func detectCurrency(for request: FuelCurrencyLocationRequest) async {
    guard stop == nil else { return }
    let location: CLLocation?
    if photoState.isHistorical {
      location = draft.photoFields.coordinate(using: presenter).map {
        CLLocation(latitude: $0.latitude, longitude: $0.longitude)
      }
    } else {
      if locationTask == nil { locationTask = Task { await fuelLogService.captureLocation() } }
      location = await locationTask?.value
    }
    let code = if let location { await GeocodingService().currencyCode(at: location) } else { nil as String? }
    guard !Task.isCancelled, request == currencyLocationRequest else { return }
    detectedCurrency = code
    completedCurrencyRequest = request
  }

  private func newStopSymbol(_ field: FuelStopDetailField) -> String? {
    stop == nil ? field.rawValue : nil
  }

  private func numberField(
    _ title: LocalizedStringKey, unit: String, text: Binding<String>,
    keyboard: UIKeyboardType
  ) -> some View {
    HStack {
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
    guard !isResolvingCurrency, draft.isValid(using: presenter) else { return }
    let rate = activeRate
    let entry = stop ?? FuelStop(recordedAt: draft.photoFields.recordedAt, driveID: driveID, currencyCode: presenter.currencyCode)
    draft.apply(to: entry, original: original, using: presenter)
    entry.currencyCode = presenter.currencyCode
    entry.needsCurrencyDetection = false
    entry.homeCurrencyCode = homeCurrency
    if entry.localTotal == nil || draft.hasUnitChange(from: original)
      || draft.photoFields.quantity != original.photoFields.quantity
      || draft.photoFields.price != original.photoFields.price {
      entry.localTotal = draft.photoFields.localTotal(using: presenter)
    }
    entry.fuelRate = rate
    entry.convertedTotal = entry.localTotal.flatMap { total in rate.map { total * $0.rate } }
    if let reading = draft.photoFields.reading {
      entry.pumpReadingData = try? JSONEncoder().encode(reading)
    }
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
        guard saveLiveStop(entry) else { return }
      }
    } else {
      if draft.hasMetadataChanges(from: original) { entry.metadataRequestID = nil }
      guard modelContext.saveChanges("edit fuel stop") else { return }
    }
    let id = entry.persistentModelID
    if stop != nil || photoState.isHistorical {
      Task { await fuelLogService.resolveStoredLocation(for: id) }
    }
    didSave = true
    dismiss()
  }

  private func saveLiveStop(_ entry: FuelStop) -> Bool {
    if locationTask?.isCancelled != false {
      locationTask = Task { await fuelLogService.captureLocation() }
    }
    let requestID = UUID()
    entry.metadataRequestID = requestID
    fuelLogService.requestOdometer(for: entry)
    modelContext.insert(entry)
    guard modelContext.saveChanges("log fuel stop") else {
      modelContext.delete(entry)
      return false
    }
    Task { await fuelLogService.enrich(entry, requestID: requestID, locationTask: locationTask) }
    Task { await fuelLogService.fillPendingOdometer() }
    return true
  }
}

private struct FuelCurrencyLocationRequest: Equatable {
  let historical: Bool
  let latitude: String
  let longitude: String
}
