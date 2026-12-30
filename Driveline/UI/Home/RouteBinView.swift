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
  @State private var showingEmptyConfirmation = false
  @State private var selectedIDs: Set<PersistentIdentifier> = []
  @State private var isRestoring = false

  private var selectedDrives: [PersistentIdentifier] {
    drives.map(\.persistentModelID).filter { selectedIDs.contains($0) }
  }

  var body: some View {
    NavigationStack {
      List {
        ForEach(Array(drives.enumerated()), id: \.element.persistentModelID) { index, drive in
          let id = drive.persistentModelID
          Button {
            if selectedIDs.remove(id) == nil {
              selectedIDs.insert(id)
            }
          } label: {
            RouteRowView(route: drive, display: RouteRow(route: drive).display,
                         style: .list(isSelected: selectedIDs.contains(id)))
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("Bin drive row \(index)")
        }
      }
      .disabled(isRestoring)
      .overlay {
        if drives.isEmpty {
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
            .disabled(drives.isEmpty || isRestoring)
        }
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        Button(action: restoreSelection) {
          Label("Restore", systemImage: "arrow.uturn.backward")
            .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(selectedDrives.isEmpty || isRestoring)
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
        Text("All drives in the Bin and their data will be permanently deleted.")
      }
    }
  }

  private func restoreSelection() {
    let ids = selectedDrives
    isRestoring = true
    Task {
      defer { isRestoring = false }
      if await driveBinService.restore(ids) {
        selectedIDs.subtract(ids)
      }
    }
  }
}
