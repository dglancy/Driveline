//
//  OdometerPresenter.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

import CoreBluetooth
import Foundation

enum OdometerPresenter {
  static func permission(_ value: CBManagerAuthorization) -> String {
    switch value {
    case .notDetermined: String(localized: "Not requested")
    case .restricted: String(localized: "Restricted")
    case .denied: String(localized: "Denied")
    case .allowedAlways: String(localized: "Allowed")
    @unknown default: String(localized: "Unknown")
    }
  }

  static func bluetooth(_ value: CBManagerState) -> String {
    switch value {
    case .unknown: String(localized: "Unknown")
    case .resetting: String(localized: "Resetting")
    case .unsupported: String(localized: "Unavailable")
    case .unauthorized: String(localized: "Unauthorized")
    case .poweredOff: String(localized: "Off")
    case .poweredOn: String(localized: "On")
    @unknown default: String(localized: "Unknown")
    }
  }

  static func connection(_ phase: AdapterState.Phase) -> String {
    switch phase {
    case .disconnected: String(localized: "Disconnected")
    case .connecting: String(localized: "Connecting…")
    case .discovering: String(localized: "Discovering GATT…")
    case .initializing: String(localized: "Initializing adapter…")
    case .ready: String(localized: "Adapter ready")
    case .reading: String(localized: "Reading…")
    case .disconnecting: String(localized: "Disconnecting…")
    case .failed: String(localized: "Connection failed or lost. See log.")
    }
  }

  static func device(_ device: AdapterState.Device) -> String {
    device.isPreferred ? String(localized: "\(device.name) (preferred)") : device.name
  }

  static func reading(_ value: AdapterState.Reading) -> String {
    switch value {
    case .idle: String(localized: "No reading yet")
    case .checking: String(localized: "Checking ECU and reading odometer…")
    case .ecuFailure(let reply): String(localized: "ECU check failed. \(detail(reply))")
    case .odometerFailure(let reply): String(localized: "ECU responded. Odometer unavailable. \(detail(reply))")
    case .transportFailure(true): String(localized: "ECU responded. Adapter communication failed during the odometer read.")
    case .transportFailure(false): String(localized: "Adapter communication failed during the ECU check.")
    case .kilometres(let value):
      Measurement(value: value, unit: UnitLength.kilometers).localizedDistanceString()
    }
  }

  private static func detail(_ reply: ELMReply) -> String {
    switch reply {
    case .value: ""
    case .noData: String(localized: "Adapter reported NO DATA.")
    case .adapterStatus(let status): String(localized: "Adapter status: \(status)")
    case .malformed: String(localized: "Malformed or unexpected reply.")
    case .conflicting: String(localized: "ECUs returned conflicting values.")
    }
  }
}
