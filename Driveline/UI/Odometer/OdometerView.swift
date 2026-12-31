//
//  OdometerView.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

import CoreBluetooth
import SwiftUI
import UIKit

struct OdometerView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  @Environment(AdapterState.self) private var adapterState
  @Environment(RouteRecordingService.self) private var driveService

  private var controlsDisabled: Bool {
    driveService.isRecording || driveService.isFinishing || adapterState.isSampling
  }

  var body: some View {
    @Bindable var adapterState = adapterState
    NavigationStack {
      Form {
        Section("Adapter") {
          if let savedAdapter = adapterState.savedAdapter {
            LabeledContent("Adapter", value: savedAdapter.name)
          }

          if adapterState.bluetooth == .poweredOff || adapterState.bluetooth == .unauthorized
            || adapterState.bluetooth == .unsupported {
            LabeledContent("Bluetooth", value: OdometerPresenter.bluetooth(adapterState.bluetooth))
          } else if adapterState.phase != .disconnected {
            Text(OdometerPresenter.connection(adapterState.phase))
              .foregroundStyle(.secondary)
          }

          Button(adapterState.scanning ? "Scanning…" : "Scan") { adapterState.scan() }
            .disabled(!adapterState.canScan || scenePhase != .active)

          if !adapterState.devices.isEmpty && !adapterState.canDisconnect && adapterState.phase != .disconnecting {
            Picker("Select a device", selection: $adapterState.selection) {
              Text("None selected").tag(nil as UUID?)
              ForEach(adapterState.devices) { device in
                Text(OdometerPresenter.device(device)).tag(Optional(device.id))
              }
            }
            .pickerStyle(.navigationLink)

            Button("Connect") { adapterState.connect() }
              .disabled(!adapterState.canConnect || scenePhase != .active)
          }

          if adapterState.canDisconnect {
            Button("Disconnect") { adapterState.disconnect() }
          }
        }
        .disabled(controlsDisabled)

        Section {
          NavigationLink("Advanced") {
            OdometerAdvancedView()
          }
        }
      }
      .navigationTitle("OBD-II Adaptor")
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

private struct OdometerAdvancedView: View {
  @Environment(\.scenePhase) private var scenePhase
  @Environment(AdapterState.self) private var adapterState
  @Environment(RouteRecordingService.self) private var driveService

  private var controlsDisabled: Bool {
    driveService.isRecording || driveService.isFinishing || adapterState.isSampling
  }

  var body: some View {
    Form {
      Section("Odometer") {
        Text(OdometerPresenter.reading(adapterState.reading))
          .accessibilityAddTraits(.updatesFrequently)
        Button("Read Odometer") { adapterState.readOdometer() }
          .disabled(controlsDisabled || adapterState.phase != .ready || scenePhase != .active)
      }

      Section("Bluetooth") {
        LabeledContent("Permission", value: OdometerPresenter.permission(adapterState.authorization))
        LabeledContent("Radio", value: OdometerPresenter.bluetooth(adapterState.bluetooth))
        LabeledContent("Connection", value: OdometerPresenter.connection(adapterState.phase))
        LabeledContent("GATT", value: adapterState.profile ?? String(localized: "None selected"))
      }

      DiagnosticLogView(log: adapterState.log)

      if adapterState.hasSavedAdapter {
        Section("Adapter") {
          Button("Delete", role: .destructive) { adapterState.forgetAdapter() }
            .disabled(controlsDisabled)
        }
      }
    }
    .navigationTitle("Advanced")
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
