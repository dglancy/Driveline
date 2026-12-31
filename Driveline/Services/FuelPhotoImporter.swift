//
//  FuelPhotoImporter.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation
import SwiftData

@MainActor
enum FuelPhotoImporter {
  static func drain(_ inbox: FuelPhotoInbox, into context: ModelContext) {
    do {
      for file in try inbox.pendingFiles() {
        do {
          let entry = try PropertyListDecoder().decode(FuelPhotoImport.self, from: Data(contentsOf: file))
          guard try persist(entry, in: context) else { continue }
          try FileManager.default.removeItem(at: file)
        } catch {
          Log.data.error("Could not import fuel stop photo: \(error.localizedDescription)")
        }
      }
    } catch {
      Log.data.error("Could not read fuel photo inbox: \(error.localizedDescription)")
    }
  }

  private static func persist(_ entry: FuelPhotoImport, in context: ModelContext) throws -> Bool {
    let id = entry.id
    var request = FetchDescriptor<FuelStop>(predicate: #Predicate { $0.photoImportID == id })
    request.fetchLimit = 1
    if try context.fetchCount(request) > 0 { return true }

    let stop = FuelStop(recordedAt: entry.recordedAt, driveID: nil, currencyCode: entry.currencyCode)
    stop.photoImportID = id
    stop.quantityLitres = entry.quantityLitres
    stop.pricePerLitre = entry.pricePerLitre
    stop.latitude = entry.latitude
    stop.longitude = entry.longitude
    stop.pumpPhoto = entry.image
    stop.fuelKind = entry.fuelKindRawValue.flatMap(FuelKind.init(rawValue:))
    stop.octane = entry.octaneRawValue.flatMap(FuelOctane.init(rawValue:))
    stop.odometerMetres = entry.odometerMetres
    context.insert(stop)
    guard context.saveChanges("import shared fuel stop photo") else {
      context.delete(stop)
      return false
    }
    return true
  }
}
