//
//  FuelPumpPhotoPreview.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI

struct FuelStopPhotoSection: View {
  @State private var showingPhoto = false
  let isScanning: Bool
  let thumbnail: Data?
  let originalPhoto: Data?

  var body: some View {
    if isScanning || thumbnail != nil {
      Section {
        if isScanning {
          VStack(spacing: 8) {
            ProgressView()
              .accessibilityHidden(true)
            Text("Analysing Photo")
              .multilineTextAlignment(.center)
          }
          .frame(maxWidth: .infinity, minHeight: 88)
        }
        if let thumbnail, let originalPhoto {
          Button {
            showingPhoto = true
          } label: {
            FuelPumpPhoto(data: thumbnail)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Pump Photo")
          .disabled(isScanning)
          .sheet(isPresented: $showingPhoto) {
            FuelPumpPhotoViewer(data: originalPhoto)
          }
        }
      }
    }
  }
}

struct FuelPumpPhotoViewer: View {
  @Environment(\.dismiss) private var dismiss
  let data: Data

  var body: some View {
    NavigationStack {
      FuelPumpPhotoZoomView(data: data)
        .accessibilityLabel("Pump Photo")
      .navigationTitle("Pump Photo")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
  }
}
