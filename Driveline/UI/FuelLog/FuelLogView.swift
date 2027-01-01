//
//  FuelLogView.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftData
import SwiftUI

enum FuelSheet: String, Identifiable {
  case add, log

  var id: String { rawValue }
}

struct FuelLogView: View {

  // MARK: - Properties

  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale
  @Environment(FuelLogService.self) private var fuelLogService
  @Query(sort: \FuelStop.recordedAt, order: .reverse) private var stops: [FuelStop]
  @AppStorage(UserPreferences.homeCurrencyKey) private var homeCurrency = UserPreferences.defaultHomeCurrency
  @State private var showingCurrencies = false
  @State private var showingEditor = false
  @State private var isSelecting = false
  @State private var selectedIDs: Set<PersistentIdentifier> = []

  private var selectedStops: [FuelStop] {
    stops.filter { selectedIDs.contains($0.persistentModelID) }
  }

  // MARK: - Body

  var body: some View {
    List(stops) { stop in
      let presenter = FuelStopPresenter(locale: locale, currencyCode: stop.currencyCode)
      let id = stop.persistentModelID
      let row = FuelLogRow(
        placeName: stop.locationName,
        date: presenter.date(stop.recordedAt),
        quantity: presenter.quantity(stop.quantityLitres),
        totalCost: stop.localTotal.map { presenter.money($0) } ?? presenter.totalCost(litres: stop.quantityLitres, perLitre: stop.pricePerLitre)
      )
      if isSelecting {
        let isSelected = selectedIDs.contains(id)
        Button {
          if isSelected { selectedIDs.remove(id) } else { selectedIDs.insert(id) }
        } label: {
          HStack(spacing: 12) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
              .foregroundStyle(Color.accentColor)
              .accessibilityHidden(true)
            row
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      } else {
        NavigationLink {
          FuelStopDetailView(stop: stop)
        } label: {
          row
        }
      }
    }
    .overlay {
      if stops.isEmpty { ContentUnavailableView("No Fuel Stops", systemImage: "fuelpump") }
    }
    .navigationTitle("Fuel Log")
    .task(id: stops.map(\.persistentModelID)) {
      await fuelLogService.resolveStoredLocations(for: stops.map(\.persistentModelID))
    }
    .task(id: homeCurrency) {
      await FuelExchangeRates.shared.prefetch(home: homeCurrency, localCurrencies: Set(stops.map(\.currencyCode)))
    }
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        if isSelecting {
          Button.cancel {
            isSelecting = false
            selectedIDs.removeAll()
          }
        } else {
          Button("Done") { dismiss() }
        }
      }
      if isSelecting {
        ToolbarItem(placement: .primaryAction) {
          Button("Select All") { selectedIDs = Set(stops.map(\.persistentModelID)) }
            .disabled(stops.isEmpty || selectedStops.count == stops.count)
        }
        if !selectedStops.isEmpty {
          ToolbarItem(placement: .bottomBar) {
            ShareLink(item: FuelLogCSV(stops: selectedStops), preview: SharePreview(Text("Fuel Log")))
          }
        }
      } else {
        ToolbarItem(placement: .primaryAction) {
          Button("Select Fuel Stops", systemImage: "checkmark.circle") { isSelecting = true }
            .disabled(stops.isEmpty)
          Button("Home Currency", systemImage: "gearshape") { showingCurrencies = true }
          Button("Log Fuel Stop", systemImage: "plus") { showingEditor = true }
        }
      }
    }
    .sheet(isPresented: $showingCurrencies) {
      NavigationStack {
        Form { FuelCurrencyPicker(title: "Home Currency", currency: $homeCurrency) }
          .navigationTitle("Home Currency")
          .toolbar { Button("Done") { showingCurrencies = false } }
      }
    }
    .sheet(isPresented: $showingEditor) {
      NavigationStack { FuelStopEditor(locale: locale) }
    }
  }
}

private struct FuelLogRow: View {

  // MARK: - Properties

  let placeName: String?
  let date: String
  let quantity: String
  let totalCost: String

  // MARK: - Body

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(placeName ?? date)
        .font(.headline)
      if placeName != nil {
        Text(date)
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          Text(quantity)
          Spacer(minLength: 0)
          Text(totalCost)
        }
        VStack(alignment: .leading) {
          Text(quantity)
          Text(totalCost)
        }
      }
      .font(.subheadline)
    }
  }
}
