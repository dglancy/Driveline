//
//  PumpPhotoMetadata.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import CoreLocation
import Foundation
import ImageIO

nonisolated struct PumpPhotoMetadata: Sendable {
  let recordedAt: Date?
  let latitude: Double?
  let longitude: Double?

  init(properties: [String: Any], timeZone: TimeZone = .current) {
    let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any]
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = timeZone
    formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
    if let date = exif?[kCGImagePropertyExifDateTimeOriginal as String] as? String {
      if let offset = exif?[kCGImagePropertyExifOffsetTimeOriginal as String] as? String {
        formatter.dateFormat += " XXX"
        recordedAt = formatter.date(from: date + " " + offset)
      } else {
        recordedAt = formatter.date(from: date)
      }
    } else {
      recordedAt = nil
    }

    let gps = properties[kCGImagePropertyGPSDictionary as String] as? [String: Any]
    if let lat = gps?[kCGImagePropertyGPSLatitude as String] as? Double,
       let lon = gps?[kCGImagePropertyGPSLongitude as String] as? Double {
      let latitude = Self.signed(lat, reference: gps?[kCGImagePropertyGPSLatitudeRef as String] as? String, negative: "S")
      let longitude = Self.signed(lon, reference: gps?[kCGImagePropertyGPSLongitudeRef as String] as? String, negative: "W")
      if CLLocationCoordinate2DIsValid(.init(latitude: latitude, longitude: longitude)) {
        self.latitude = latitude
        self.longitude = longitude
        return
      }
    }
    latitude = nil
    longitude = nil
  }

  private static func signed(_ value: Double, reference: String?, negative: String) -> Double {
    reference == negative ? -abs(value) : value
  }
}
