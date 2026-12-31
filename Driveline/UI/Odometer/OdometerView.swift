//
//  OdometerView.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

import SwiftUI
import UIKit

struct OdometerView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  @Environment(AdapterState.self) private var adapterState
  @Environment(RouteRecordingService.self) private var driveService

  var body: some View {
    @Bindable var adapterState = adapterState
    NavigationStack {
      Form {
        Section("Adapter") {
          LabeledContent("Adapter", value: adapterState.savedAdapter?.name ?? String(localized: "None selected"))
          if adapterState.hasSavedAdapter {
            Button("Delete", role: .destructive) { adapterState.forgetAdapter() }
          }
        }
        .disabled(driveService.isRecording || driveService.isFinishing || adapterState.isSampling)

        Section("Bluetooth") {
          LabeledContent("Permission", value: OdometerPresenter.permission(adapterState.authorization))
          LabeledContent("Radio", value: OdometerPresenter.bluetooth(adapterState.bluetooth))
          LabeledContent("Connection", value: OdometerPresenter.connection(adapterState.phase))
          Button(adapterState.scanning ? "Scanning…" : "Scan") { adapterState.scan() }
            .disabled(!adapterState.canScan || scenePhase != .active)
          Picker("Adapter", selection: $adapterState.selection) {
            Text("Select a device").tag(nil as UUID?)
            ForEach(adapterState.devices) { device in
              Text(OdometerPresenter.device(device)).tag(Optional(device.id))
            }
          }
          .pickerStyle(.navigationLink)
          .disabled(adapterState.canDisconnect || adapterState.phase == .disconnecting)
          Button("Connect") { adapterState.connect() }
            .disabled(!adapterState.canConnect || scenePhase != .active)
          Button("Disconnect") { adapterState.disconnect() }
            .disabled(!adapterState.canDisconnect)
          LabeledContent("GATT", value: adapterState.profile ?? String(localized: "None selected"))
        }

        .disabled(driveService.isRecording || driveService.isFinishing || adapterState.isSampling)

        Section("Odometer") {
          Text(OdometerPresenter.reading(adapterState.reading))
            .accessibilityAddTraits(.updatesFrequently)
          Button("Read Odometer") { adapterState.readOdometer() }
            .disabled(adapterState.phase != .ready || scenePhase != .active)
        }

        .disabled(driveService.isRecording || driveService.isFinishing || adapterState.isSampling)

        DiagnosticLogView(log: adapterState.log)
      }
      .navigationTitle("OBD-II Odometer")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button.cancel { dismiss() }
        }
      }
    }
    .task {
      if !driveService.isRecording, !driveService.isFinishing, !adapterState.isSampling {
        adapterState.reconnectSavedAdapter()
      }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .background, !adapterState.isSampling { adapterState.disconnect() }
    }
    .onDisappear {
      if !adapterState.isSampling { adapterState.disconnect() }
    }
  }
}

private struct DiagnosticLogView: View {
  let log: String

  var body: some View {
    Section("Diagnostic Log") {
      Button("Copy Log", systemImage: "doc.on.doc") { UIPasteboard.general.string = log }
        .disabled(log.isEmpty)
      if log.isEmpty {
        Text("Scan to start the log.")
          .foregroundStyle(.secondary)
      } else {
        Text(verbatim: log)
          .font(.footnote.monospaced())
          .textSelection(.enabled)
      }
    }
  }
}
