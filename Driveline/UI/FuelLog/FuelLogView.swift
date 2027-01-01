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
  @Environment(RouteBinService.self) private var binService
  @Query(filter: #Predicate<FuelStop> { $0.deletedAt == nil }, sort: \FuelStop.recordedAt, order: .reverse) private var stops: [FuelStop]
  @AppStorage(UserPreferences.homeCurrencyKey) private var homeCurrency = UserPreferences.defaultHomeCurrency
  @State private var showingCurrencies = false
  @State private var showingEditor = false
  @State private var isSelecting = false
  @State private var isDeleting = false
  @State private var selectedIDs: Set<PersistentIdentifier> = []
  @State private var shareItem: ShareItem?
  @State private var showingExportError = false

  private var exportErrorTitle: String { ExportError.fileWriteFailure.errorDescription ?? "" }

  private var selectedStops: [FuelStop] {
    stops.filter { selectedIDs.contains($0.persistentModelID) }
  }

  // MARK: - Body

  var body: some View {
    stopList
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
          Button.cancel(action: exitSelection)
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
          ToolbarItemGroup(placement: .bottomBar) {
            Button("Share", systemImage: "square.and.arrow.up", action: shareSelection)
            Button(role: .destructive) {
              deleteStops(selectedStops)
            } label: {
              Label("Delete", systemImage: "trash")
            }
          }
        }
      } else {
        ToolbarItemGroup(placement: .topBarTrailing) {
          Button("Select Fuel Stops", systemImage: "checkmark.circle") { isSelecting = true }
            .disabled(stops.isEmpty)
          Button("Home Currency", systemImage: "gearshape") { showingCurrencies = true }
        }
        ToolbarItem(placement: .primaryAction) {
          Button("Log Fuel Stop", systemImage: "plus") { showingEditor = true }
            .accessibilityIdentifier("AddFuelStopFromLog")
        }
        .visibilityPriority(.high)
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
    .sheet(item: $shareItem) { item in
      ActivityView(activityItems: [item.url]) { completed in
        shareItem = nil
        if completed { exitSelection() }
      }
    }
    .alert(exportErrorTitle, isPresented: $showingExportError) {
      Button("OK", role: .cancel) {}
    }
  }

  private var stopList: some View {
    List {
      ForEach(stops) { stop in
        FuelLogEntry(
          stop: stop,
          isSelected: isSelecting ? selectedIDs.contains(stop.persistentModelID) : nil
        ) {
          let id = stop.persistentModelID
          if selectedIDs.contains(id) { selectedIDs.remove(id) } else { selectedIDs.insert(id) }
        }
        .accessibilityIdentifier("Fuel log row")
      }
      .onDelete(perform: isSelecting ? nil : { offsets in
        deleteRows(at: offsets)
      })
    }
    .disabled(isDeleting)
  }

  private func deleteRows(at offsets: IndexSet) {
    deleteStops(offsets.map { stops[$0] })
  }

  private func deleteStops(_ stops: [FuelStop]) {
    guard !isDeleting else { return }
    let ids = stops.map(\.persistentModelID)
    isDeleting = true
    Task {
      defer { isDeleting = false }
      if await binService.moveToBin(ids), isSelecting {
        exitSelection()
      }
    }
  }

  private func shareSelection() {
    do {
      let url = try FuelLogCSV(stops: selectedStops).writeFile()
      shareItem = ShareItem(url: url)
    } catch {
      Log.ui.error("Failed to write fuel log CSV: \(error.localizedDescription)")
      showingExportError = true
    }
  }

  private func exitSelection() {
    isSelecting = false
    selectedIDs.removeAll()
  }
}

struct FuelLogEntry: View {
  @Environment(\.locale) private var locale

  let stop: FuelStop
  let isSelected: Bool?
  let onToggle: () -> Void

  var body: some View {
    let presenter = FuelStopPresenter(locale: locale, currencyCode: stop.currencyCode)
    let details = FuelLogRow(
      placeName: stop.locationName,
      date: presenter.date(stop.recordedAt),
      quantity: presenter.quantity(stop.quantityLitres),
      totalCost: stop.localTotal.map { presenter.money($0) } ?? presenter.totalCost(litres: stop.quantityLitres, perLitre: stop.pricePerLitre)
    )
    let row = HStack(spacing: 13) {
      RowIconBadge.fuelStop
      details
    }
    if let isSelected {
      Button(action: onToggle) {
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
