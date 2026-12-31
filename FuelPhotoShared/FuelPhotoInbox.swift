//
//  FuelPhotoInbox.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation

nonisolated struct FuelPhotoImport: Codable, Sendable {
  let id: UUID
  let recordedAt: Date
  let quantityLitres: Double
  let pricePerLitre: Decimal
  let currencyCode: String
  let latitude: Double?
  let longitude: Double?
  let image: Data
  var fuelKindRawValue: String?
  var octaneRawValue: String?
  var odometerMetres: Double?
  var exactQuantityLitres: Decimal?
  var localTotal: Decimal?
  var reading: PumpReading?
  var needsCurrencyDetection: Bool?
}

nonisolated struct FuelPhotoInbox {
  let directory: URL

  static var shared: Self? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.targatrips.Driveline")
      .map { Self(directory: $0.appending(path: "FuelPhotoInbox", directoryHint: .isDirectory)) }
  }

  func enqueue(_ entry: FuelPhotoImport) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    try encoder.encode(entry).write(
      to: directory.appending(path: entry.id.uuidString + ".fuelstop"),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    )
  }

  func pendingFiles() throws -> [URL] {
    guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
    return try FileManager.default.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
    ).filter { $0.pathExtension == "fuelstop" }
  }
}
