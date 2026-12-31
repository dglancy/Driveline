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
  @Query(sort: \FuelStop.recordedAt, order: .reverse) private var stops: [FuelStop]
  @AppStorage(UserPreferences.homeCurrencyKey) private var homeCurrency = UserPreferences.defaultHomeCurrency
  @State private var showingCurrencies = false
  @State private var showingEditor = false

  // MARK: - Body

  var body: some View {
    List(stops) { stop in
      let presenter = FuelStopPresenter(locale: locale, currencyCode: stop.currencyCode)
      NavigationLink {
        FuelStopDetailView(stop: stop)
      } label: {
        FuelLogRow(
          placeName: stop.placeName,
          date: presenter.date(stop.recordedAt),
          quantity: presenter.quantity(stop.quantityLitres),
          totalCost: stop.localTotal.map { presenter.money($0) } ?? presenter.totalCost(litres: stop.quantityLitres, perLitre: stop.pricePerLitre)
        )
      }
    }
    .overlay {
      if stops.isEmpty { ContentUnavailableView("No Fuel Stops", systemImage: "fuelpump") }
    }
    .navigationTitle("Fuel Log")
    .task(id: homeCurrency) {
      await FuelExchangeRates.shared.prefetch(home: homeCurrency, localCurrencies: Set(stops.map(\.currencyCode)))
    }
    .toolbar {
      ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
      ToolbarItem(placement: .primaryAction) {
        Button("Home Currency", systemImage: "gearshape") { showingCurrencies = true }
        Button("Log Fuel Stop", systemImage: "plus") { showingEditor = true }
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
