//
//  GeocodingService.swift
//  Driveline
//
//  Created by Damien Glancy on 31/05/2026.
//

import CoreLocation
import Foundation
import MapKit

// MARK: - Protocol

protocol GeocodingServiceProtocol: Sendable {

  // MARK: - Actions

  func reverseGeocode(location: CLLocation) async -> String?
}

// MARK: - GeocodingService

final class GeocodingService: GeocodingServiceProtocol, Sendable {

  // MARK: - Types

  struct PlaceNameComponents {
    let subLocality: String?
    let locality: String?
    let cityWithContext: String?
    let cityName: String?
    let shortAddress: String?
    let name: String?
  }

  // MARK: - Actions

  func reverseGeocode(location: CLLocation) async -> String? {
    guard let request = MKReverseGeocodingRequest(location: location),
          let mapItem = try? await request.mapItems.first else { return nil }

    let placemark = (mapItem as LegacyMapItemPlacemark).deprecatedPlacemark

    let components = PlaceNameComponents(
      subLocality: placemark.subLocality,
      locality: placemark.locality,
      cityWithContext: mapItem.addressRepresentations?.cityWithContext,
      cityName: mapItem.addressRepresentations?.cityName,
      shortAddress: mapItem.address?.shortAddress,
      name: mapItem.name
    )
    return Self.composePlaceName(from: components)
  }

  func fuelStopLocation(at location: CLLocation) async -> (place: String?, country: String)? {
    guard let request = MKReverseGeocodingRequest(location: location),
          let item = try? await request.mapItems.first else { return nil }
    let representations = item.addressRepresentations
    let placemark = (item as LegacyMapItemPlacemark).deprecatedPlacemark
    guard let country = representations?.regionName ?? placemark.country else { return nil }
    let place = Self.composePlaceName(from: PlaceNameComponents(
      subLocality: placemark.subLocality, locality: placemark.locality,
      cityWithContext: nil, cityName: representations?.cityName,
      shortAddress: item.address?.shortAddress, name: item.name
    ))
    return (place, country)
  }

  func currencyCode(at location: CLLocation) async -> String? {
    guard let request = MKReverseGeocodingRequest(location: location),
          let item = try? await request.mapItems.first,
          let region = item.addressRepresentations?.region else { return nil }
    return Self.currencyCode(for: region)
  }

  nonisolated static func currencyCode(for region: Locale.Region) -> String? {
    Locale(identifier: "und_\(region.identifier)").currency?.identifier
  }

  // MARK: - Helpers

  nonisolated static func composePlaceName(from components: PlaceNameComponents) -> String? {
    if let subLocality = components.subLocality {
      if let locality = components.locality, locality != subLocality {
        return "\(subLocality), \(locality)"
      }
      return subLocality
    }
    if let cityWithContext = components.cityWithContext { return cityWithContext }
    if let cityName = components.cityName { return cityName }
    return components.shortAddress ?? components.name
  }
}

// MARK: - Legacy Placemark Bridge

// MKAddressRepresentations / MKAddress (iOS 26) do not expose sub-locality.
// The only public property that does is the deprecated MKMapItem.placemark.
// Routing access through this protocol silences the deprecation warning at
// the call site without resorting to KVC.
private protocol LegacyMapItemPlacemark {

  // MARK: - Computed Properties

  var deprecatedPlacemark: CLPlacemark { get }
}

extension MKMapItem: LegacyMapItemPlacemark {
  @available(*, deprecated)
  fileprivate var deprecatedPlacemark: CLPlacemark { placemark }
}
