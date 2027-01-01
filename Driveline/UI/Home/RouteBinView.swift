//
//  RouteBinView.swift
//  Driveline
//
//  Created by Damien Glancy on 29/12/2026.
//

import SwiftData
import SwiftUI

struct RouteBinView: View {

  @Environment(\.dismiss) private var dismiss
  @Environment(RouteBinService.self) private var driveBinService
  @Query(filter: #Predicate<Route> { $0.deletedAt != nil }, sort: \Route.deletedAt, order: .reverse)
  private var drives: [Route]
  @Query(filter: #Predicate<FuelStop> { $0.deletedAt != nil }, sort: \FuelStop.deletedAt, order: .reverse)
  private var fuelStops: [FuelStop]
  @State private var showingEmptyConfirmation = false
  @State private var selectedIDs: Set<PersistentIdentifier> = []
  @State private var isRestoring = false

  private var entries: [BinEntry] {
    let driveEntries = drives.enumerated().map { BinEntry.drive($0.element, index: $0.offset) }
    return (driveEntries + fuelStops.map(BinEntry.fuelStop)).sorted { $0.deletedAt > $1.deletedAt }
  }

  private var selectedEntries: [PersistentIdentifier] {
    entries.map(\.id).filter { selectedIDs.contains($0) }
  }

  var body: some View {
    NavigationStack {
      List(entries) { entry in
        let isSelected = selectedIDs.contains(entry.id)
        switch entry {
        case .drive(let drive, let index):
          Button {
            toggleSelection(entry.id)
          } label: {
            RouteRowView(route: drive, display: RouteRow(route: drive).display,
                         style: .list(isSelected: isSelected))
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(isSelected ? .isSelected : [])
          .accessibilityIdentifier("Bin drive row \(index)")
        case .fuelStop(let stop):
          FuelLogEntry(stop: stop, isSelected: isSelected) { toggleSelection(entry.id) }
            .accessibilityIdentifier("Bin fuel stop row")
        }
      }
      .disabled(isRestoring)
      .overlay {
        if entries.isEmpty {
          ContentUnavailableView("The Bin Is Empty", systemImage: "trash")
        }
      }
      .navigationTitle("Bin")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Done") { dismiss() }
        }
        ToolbarItem(placement: .primaryAction) {
          Button("Empty Bin", role: .destructive) { showingEmptyConfirmation = true }
            .disabled(entries.isEmpty || isRestoring)
        }
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        Button(action: restoreSelection) {
          Label("Restore", systemImage: "arrow.uturn.backward")
            .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(selectedEntries.isEmpty || isRestoring)
        .padding()
        .frame(maxWidth: .infinity)
        .background(.bar)
      }
      .alert("Empty Bin?", isPresented: $showingEmptyConfirmation) {
        Button("Empty Bin", role: .destructive) {
          Task { await driveBinService.emptyBin() }
        }
        Button.cancel()
      } message: {
        Text("All drives and fuel stops in the Bin and their data will be permanently deleted.")
      }
    }
  }

  private func toggleSelection(_ id: PersistentIdentifier) {
    if selectedIDs.remove(id) == nil {
      selectedIDs.insert(id)
    }
  }

  private func restoreSelection() {
    let ids = selectedEntries
    isRestoring = true
    Task {
      defer { isRestoring = false }
      if await driveBinService.restore(ids) {
        selectedIDs.subtract(ids)
      }
    }
  }
}

private enum BinEntry: Identifiable {
  case drive(Route, index: Int)
  case fuelStop(FuelStop)

  var id: PersistentIdentifier {
    switch self {
    case .drive(let drive, _): drive.persistentModelID
    case .fuelStop(let stop): stop.persistentModelID
    }
  }

  var deletedAt: Date {
    switch self {
    case .drive(let drive, _): drive.deletedAt ?? .distantPast
    case .fuelStop(let stop): stop.deletedAt ?? .distantPast
    }
  }
}
