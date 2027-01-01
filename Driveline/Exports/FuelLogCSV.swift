//
//  FuelLogCSV.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

struct FuelLogCSV: Transferable {

  // MARK: - Properties

  let data: Data

  // MARK: - Lifecycle

  init(stops: [FuelStop], timeZone: TimeZone = .current) {
    let header = "Date,Odometer (km),Litres,Amount per Litre,Total,Fuel Type,Octane,Location"
    let locale = Locale(identifier: "en_US_POSIX")
    let dateFormatter = DateFormatter()
    dateFormatter.locale = locale
    dateFormatter.timeZone = timeZone
    dateFormatter.dateFormat = "dd/MM/yyyy"
    let number = Decimal.FormatStyle(locale: locale).grouping(.never)
    let twoDecimals = number.precision(.fractionLength(2))
    let unitPrice = number.precision(.fractionLength(2...3))
    let records = stops.map { stop in
      let litres = stop.exactQuantityLitres ?? Decimal(stop.quantityLitres)
      let total = stop.localTotal ?? litres * stop.pricePerLitre
      let columns = [
        dateFormatter.string(from: stop.recordedAt),
        stop.odometerMetres.map { String($0 / 1_000) } ?? "",
        litres.formatted(twoDecimals),
        stop.pricePerLitre.formatted(unitPrice),
        total.formatted(twoDecimals),
        stop.fuelKindRawValue ?? "",
        stop.octaneRawValue ?? "",
        stop.locationName ?? ""
      ]
      return columns.map(Self.escape).joined(separator: ",")
    }
    data = Data(([header] + records).joined(separator: "\r\n").appending("\r\n").utf8)
  }

  // MARK: - Transferable

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(exportedContentType: .commaSeparatedText) { csv in
      let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
      let url = directory.appending(path: Self.fileName(exportedAt: .now))
      try csv.data.write(to: url, options: [.atomic, .completeFileProtection])
      return SentTransferredFile(url)
    }
  }

  // MARK: - File Naming

  nonisolated static func fileName(exportedAt date: Date, timeZone: TimeZone = .current) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = timeZone
    formatter.dateFormat = "EEE, d MMM yyyy"
    return "Fuel Log - \(formatter.string(from: date)).csv"
  }

  // MARK: - Private

  private static func escape(_ field: String) -> String {
    guard field.utf8.contains(where: { $0 == 34 || $0 == 44 || $0 == 13 || $0 == 10 }) else { return field }
    return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
  }
}
