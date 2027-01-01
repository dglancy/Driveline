//
//  FuelStopDetailView.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import MapKit
import SwiftData
import SwiftUI
import WeatherKit

struct FuelStopDetailView: View {

  // MARK: - Properties

  let stop: FuelStop
  @Environment(\.dismiss) private var dismiss
  @Environment(RouteBinService.self) private var binService
  @Environment(\.modelContext) private var modelContext
  @Environment(\.locale) private var locale
  @State private var showingPhoto = false
  @State private var photo: (data: Data, preview: UIImage)?
  @State private var showingEditor = false
  @State private var isDeleting = false
  @State private var weatherAttribution: WeatherAttribution?

  // MARK: - Computed Properties

  private var coordinate: CLLocationCoordinate2D? {
    guard let latitude = stop.latitude, let longitude = stop.longitude else { return nil }
    let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    return CLLocationCoordinate2DIsValid(coordinate) ? coordinate : nil
  }

  private var hasWeather: Bool { stop.weatherCondition != nil || stop.temperatureCelsius != nil }

  // MARK: - Body

  var body: some View {
    let presenter = FuelStopPresenter(locale: locale, currencyCode: stop.currencyCode)
    VStack(spacing: 0) {
      if let coordinate {
        FuelStopMap(coordinate: coordinate)
      }
      details(presenter: presenter)
    }
    .task(id: hasWeather) {
      guard hasWeather else { return }
      weatherAttribution = try? await WeatherService.shared.attribution
    }
    .task { await FuelPhotoImporter.fillConversion(for: stop.persistentModelID, in: modelContext) }
    .task(id: stop.persistentModelID) {
      photo = nil
      let loaded = await FuelStopPhotoLoader.load(id: stop.persistentModelID, container: modelContext.container)
      guard !Task.isCancelled, let loaded else { return }
      photo = (loaded.data, UIImage(cgImage: loaded.preview))
    }
    .navigationTitle("Fuel Stop")
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("Edit", systemImage: "pencil") { showingEditor = true }
          .disabled(isDeleting)
      }
      ToolbarItem(placement: .bottomBar) {
        Button(role: .destructive, action: deleteStop) {
          Label("Delete Fuel Stop", systemImage: "trash")
        }
        .disabled(isDeleting)
      }
    }
    .sheet(isPresented: $showingEditor) {
      NavigationStack { FuelStopEditor(stop: stop, locale: locale) }
    }
    .sheet(isPresented: $showingPhoto) {
      if let photo {
        FuelPumpPhotoViewer(data: photo.data)
      }
    }
  }

  private func deleteStop() {
    guard !isDeleting else { return }
    let id = stop.persistentModelID
    isDeleting = true
    Task {
      defer { isDeleting = false }
      if await binService.moveToBin([id]) { dismiss() }
    }
  }

  // MARK: - Private Views

  private func details(presenter: FuelStopPresenter) -> some View {
    List {
      Section {
        FuelStopDetailRow(field: .dateAndTime, value: Text(presenter.date(stop.recordedAt)))
        FuelStopDetailRow(field: .fuelType, value: Text(FuelStopPresenter.fuelKindName(stop.fuelKind)))
        FuelStopDetailRow(field: .octane, value: Text(FuelStopPresenter.octaneName(stop.octane)))
        FuelStopDetailRow(field: .fuelQuantity, value: Text(presenter.quantity(stop.quantityLitres)))
        FuelStopDetailRow(field: .pricePerUnit, value: Text(presenter.price(stop.pricePerLitre)))
        FuelStopDetailRow(
          field: .totalCost,
          value: Text(stop.localTotal.map { presenter.money($0) } ?? presenter.totalCost(litres: stop.quantityLitres, perLitre: stop.pricePerLitre))
        )
        if let rate = stop.fuelRate, rate.base != rate.quote, let total = stop.convertedTotal {
          LabeledContent(presenter.homeTotalTitle(code: rate.quote), value: presenter.money(total, code: rate.quote))
          LabeledContent("Rate Date", value: presenter.rateDate(rate.date))
        } else if let home = stop.homeCurrencyCode, home != stop.currencyCode, stop.fuelRate == nil {
          Text("Exchange Rate Unavailable").foregroundStyle(.secondary)
        }
        if let odometer = presenter.odometer(stop.odometerMetres) {
          FuelStopDetailRow(field: .odometer, value: Text(odometer))
        }
      } header: {
        if let place = stop.locationName {
          Text(place)
            .font(.title.weight(.bold))
            .foregroundStyle(.primary)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
        }
      }
      if let photo {
        Section {
          Button { showingPhoto = true } label: {
            Image(uiImage: photo.preview)
              .resizable()
              .scaledToFit()
              .accessibilityLabel("Pump Photo")
          }
        } header: {
          Text("Pump Photo")
        }
      }
      if hasWeather {
        FuelStopWeatherSection(
          condition: stop.weatherCondition,
          temperature: presenter.temperature(stop.temperatureCelsius),
          weatherAttribution: weatherAttribution
        )
      }
    }
    .listStyle(.insetGrouped)
  }
}

private struct FuelStopWeatherSection: View {
  let condition: String?
  let temperature: String?
  let weatherAttribution: WeatherAttribution?

  var body: some View {
    Section {
      if let condition {
        FuelStopDetailRow(field: .conditions, value: Text(condition))
      }
      if let temperature {
        FuelStopDetailRow(field: .temperature, value: Text(temperature))
      }
    } header: {
      Text("Weather")
    } footer: {
      if let weatherAttribution {
        WeatherAttributionFooter(
          legalURL: weatherAttribution.legalPageURL,
          lightMarkURL: weatherAttribution.combinedMarkLightURL,
          darkMarkURL: weatherAttribution.combinedMarkDarkURL
        )
      }
    }
  }
}

private struct FuelStopMap: View {

  let coordinate: CLLocationCoordinate2D

  var body: some View {
    Map(initialPosition: .region(MKCoordinateRegion(
      center: coordinate, latitudinalMeters: 800, longitudinalMeters: 800
    )), interactionModes: []) {
      Marker("Fuel Stop", systemImage: "fuelpump", coordinate: coordinate)
    }
    .mapStyle(.standard(emphasis: .muted))
    .id([coordinate.latitude, coordinate.longitude])
    .frame(height: 230)
  }
}

private struct FuelStopDetailRow: View {
  let field: FuelStopDetailField
  let value: Text

  var body: some View {
    LabeledContent {
      value
    } label: {
      Label {
        Text(field.title)
      } icon: {
        FuelPhotoFieldIcon(symbol: field.rawValue)
      }
    }
  }
}

enum FuelStopDetailField: String, CaseIterable {
  case dateAndTime = "calendar.badge.clock"
  case fuelType = "fuelpump"
  case octane = "flame"
  case fuelQuantity = "drop"
  case pricePerUnit = "tag"
  case totalCost = "creditcard"
  case odometer = "gauge"
  case conditions = "cloud.sun"
  case temperature = "thermometer.medium"

  var title: LocalizedStringResource {
    switch self {
    case .dateAndTime: "Date and Time"
    case .fuelType: "Fuel Type"
    case .octane: "Octane"
    case .fuelQuantity: "Fuel Quantity"
    case .pricePerUnit: "Price per Unit"
    case .totalCost: "Total Cost"
    case .odometer: "Odometer"
    case .conditions: "Conditions"
    case .temperature: "Temperature"
    }
  }
}
