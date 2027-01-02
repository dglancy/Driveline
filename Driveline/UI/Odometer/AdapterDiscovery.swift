//
//  AdapterDiscovery.swift
//  Driveline
//
//  Created by Damien Glancy on 02/01/2027.
//

import CoreBluetooth

@MainActor
struct AdapterDiscovery {
  private var rx: CBCharacteristic?
  private var tx: CBCharacteristic?
  private var discoveryFailed = false

  var channels: (rx: CBCharacteristic, tx: CBCharacteristic)? {
    guard !discoveryFailed, let rx, let tx else { return nil }
    return (rx, tx)
  }

  mutating func inspect(_ service: CBService, error: (any Error)?, record: (String) -> Void) {
    if let error {
      record("GATT \(service.uuid) discovery failed: \(error.localizedDescription)")
      if service.uuid == CBUUID(string: "18F0") { discoveryFailed = true }
    }
    for characteristic in service.characteristics ?? [] {
      let properties = characteristic.properties
      let flags: [(CBCharacteristicProperties, String)] = [
        (.read, "read"), (.write, "write"), (.writeWithoutResponse, "writeWithoutResponse"),
        (.notify, "notify"), (.indicate, "indicate"), (.broadcast, "broadcast"),
        (.authenticatedSignedWrites, "signedWrite"), (.extendedProperties, "extended"),
        (.notifyEncryptionRequired, "encryptedNotify"), (.indicateEncryptionRequired, "encryptedIndicate")
      ]
      let names = flags.filter { properties.contains($0.0) }.map(\.1).joined(separator: ", ")
      record("GATT \(service.uuid)/\(characteristic.uuid) [\(names)] flags=\(properties.rawValue)")
      guard service.uuid == CBUUID(string: "18F0") else { continue }
      if characteristic.uuid == CBUUID(string: "2AF0"),
         !properties.isDisjoint(with: [.notify, .indicate]) {
        rx = characteristic
      }
      if characteristic.uuid == CBUUID(string: "2AF1"),
         !properties.isDisjoint(with: [.write, .writeWithoutResponse]) {
        tx = characteristic
      }
    }
  }
}
