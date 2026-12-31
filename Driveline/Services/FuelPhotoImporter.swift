//
//  FuelPhotoImporter.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreLocation
import Foundation
import SwiftData

@MainActor
enum FuelPhotoImporter {
  @discardableResult
  static func drain(_ inbox: FuelPhotoInbox, into context: ModelContext) -> [PersistentIdentifier] {
    var imported: [PersistentIdentifier] = []
    do {
      for file in try inbox.pendingFiles() {
        do {
          let entry = try PropertyListDecoder().decode(FuelPhotoImport.self, from: Data(contentsOf: file))
          guard let id = try persist(entry, in: context) else { continue }
          imported.append(id)
          try FileManager.default.removeItem(at: file)
        } catch {
          Log.data.error("Could not import fuel stop photo: \(error.localizedDescription)")
        }
      }
    } catch {
      Log.data.error("Could not read fuel photo inbox: \(error.localizedDescription)")
    }
    return imported
  }

  private static func persist(_ entry: FuelPhotoImport, in context: ModelContext) throws -> PersistentIdentifier? {
    let id = entry.id
    var request = FetchDescriptor<FuelStop>(predicate: #Predicate { $0.photoImportID == id })
    request.fetchLimit = 1
    if let existing = try context.fetch(request).first { return existing.persistentModelID }

    let stop = FuelStop(recordedAt: entry.recordedAt, driveID: nil, currencyCode: entry.currencyCode)
    stop.photoImportID = id
    stop.quantityLitres = entry.quantityLitres
    stop.pricePerLitre = entry.pricePerLitre
    stop.exactQuantityLitres = entry.exactQuantityLitres
    stop.localTotal = entry.localTotal
    stop.needsCurrencyDetection = entry.needsCurrencyDetection
    stop.pumpReadingData = entry.reading.flatMap { try? JSONEncoder().encode($0) }
    stop.homeCurrencyCode = UserPreferences().homeCurrency
    stop.latitude = entry.latitude
    stop.longitude = entry.longitude
    stop.pumpPhoto = entry.image
    stop.fuelKind = entry.fuelKindRawValue.flatMap(FuelKind.init(rawValue:))
    stop.octane = entry.octaneRawValue.flatMap(FuelOctane.init(rawValue:))
    stop.odometerMetres = entry.odometerMetres
    context.insert(stop)
    guard context.saveChanges("import shared fuel stop photo") else {
      context.delete(stop)
      return nil
    }
    return stop.persistentModelID
  }

  static func fillConversion(for id: PersistentIdentifier, in context: ModelContext) async {
    guard let stop = findStop(id, in: context), stop.fuelRate == nil, let home = stop.homeCurrencyCode else { return }
    let recordedAt = stop.recordedAt
    let base = stop.currencyCode
    let day = FuelExchangeRates.day(recordedAt)
    var resolvedBase = base
    let needsDetection = stop.needsCurrencyDetection == true
    if needsDetection,
       let latitude = stop.latitude, let longitude = stop.longitude {
      let location = CLLocation(latitude: latitude, longitude: longitude)
      guard let detected = await GeocodingService().currencyCode(at: location) else { return }
      resolvedBase = detected
    }
    let rate = await FuelExchangeRates.shared.lookup(
      base: resolvedBase, quote: home, day: day == FuelExchangeRates.day(.now) ? nil : day
    )
    guard !Task.isCancelled,
          let current = findStop(id, in: context),
          !current.isDeleted, current.fuelRate == nil,
          current.recordedAt == recordedAt, current.currencyCode == base, current.homeCurrencyCode == home,
          (current.needsCurrencyDetection == true) == needsDetection else { return }

    let total = current.localTotal ?? (current.exactQuantityLitres ?? Decimal(current.quantityLitres)) * current.pricePerLitre
    current.currencyCode = resolvedBase
    current.needsCurrencyDetection = false
    current.localTotal = total
    current.fuelRate = rate
    current.convertedTotal = rate.map { total * $0.rate }
    context.saveChanges("save fuel conversion")
  }

  private static func findStop(_ id: PersistentIdentifier, in context: ModelContext) -> FuelStop? {
    let descriptor = FetchDescriptor<FuelStop>(predicate: #Predicate { $0.persistentModelID == id })
    return try? context.fetch(descriptor).first
  }
}
