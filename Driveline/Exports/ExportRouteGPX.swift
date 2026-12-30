//
//  ExportRouteGPX.swift
//  Driveline
//
//  Created by Damien Glancy on 31/05/2026.
//

import Foundation

// MARK: - GPX export service

final class ExportRouteGPX: ExportingRoute {

  // MARK: - Actions

  func export(route: Route) async throws -> URL {
    let positions = route.orderedPositions
    guard !positions.isEmpty else { throw ExportError.emptyDrive }

    let xml = xmlString(title: route.displayName, positions: positions, route: route)

    guard let data = xml.data(using: .utf8) else {
      throw ExportError.gpxEncodingFailed
    }

    return try write(data, for: route, type: .gpx)
  }

  // MARK: - Private

  private func xmlString(title: String, positions: [Position], route: Route) -> String {
    let iso = ISO8601DateFormatter()
    let trksegs = splitIntoSegments(positions).map { trksegsXML(for: $0, iso: iso) }.joined(separator: "\n")

    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <gpx xmlns="http://www.topografix.com/GPX/1/1" xmlns:drv="https://www.targatrips.com/gpx/v1" xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1" version="1.1" creator="\(Constants.App.GPXCreator)">
      <trk>
        <name>\(xmlEscaped(title))</name>
    \(extensionsXML(for: route))
    \(trksegs)
      </trk>
    </gpx>
    """
  }

  private func trksegsXML(for positions: [Position], iso: ISO8601DateFormatter) -> String {
    let trkpts = positions.map { pos in
      """
            <trkpt lat="\(pos.latitude)" lon="\(pos.longitude)">
              <ele>\(pos.altitude)</ele>
              <time>\(iso.string(from: pos.timestamp))</time>
              <extensions>
                <gpxtpx:TrackPointExtension>
                  <gpxtpx:speed>\(pos.speed)</gpxtpx:speed>
                </gpxtpx:TrackPointExtension>
              </extensions>
            </trkpt>
      """
    }.joined(separator: "\n")
    return """
        <trkseg>
    \(trkpts)
        </trkseg>
    """
  }

  private func splitIntoSegments(_ positions: [Position]) -> [[Position]] {
    guard !positions.isEmpty else { return [] }
    var segments: [[Position]] = [[positions[0]]]
    for i in 1..<positions.count {
      let gap = positions[i].timestamp.timeIntervalSince(positions[i - 1].timestamp)
      if gap > Constants.Configuration.trackSegmentGapThreshold {
        segments.append([positions[i]])
      } else {
        segments[segments.count - 1].append(positions[i])
      }
    }
    return segments
  }

  private func extensionsXML(for route: Route) -> String {
    let kmh = Constants.Statistics.metresPerSecondToKilometresPerHour
    let weatherXML = weatherExtensionXML(for: route)
    return """
          <extensions>
            <drv:classifications>
              <drv:category>\(route.category.rawValue.lowercased())</drv:category>
            </drv:classifications>
            <drv:stats>
              <drv:distanceMetres>\(number(route.distanceMetres))</drv:distanceMetres>
              <drv:durationSeconds>\(Int(route.activeDurationSeconds))</drv:durationSeconds>
              <drv:averageSpeedKmh>\(number(route.avgSpeedMetresPerSecond * kmh))</drv:averageSpeedKmh>
              <drv:meanSpeedKmh>\(number(route.meanSpeedMetresPerSecond * kmh))</drv:meanSpeedKmh>
              <drv:speedStandardDeviationKmh>\(number(route.speedStandardDeviationMetresPerSecond * kmh))</drv:speedStandardDeviationKmh>
              <drv:speedVarianceKmh2>\(number(route.speedVarianceMetresPerSecondSquared * kmh * kmh))</drv:speedVarianceKmh2>
              <drv:percentTimeAbove80Kmh>\(number(route.fractionOfTimeAboveHighSpeed * 100))</drv:percentTimeAbove80Kmh>
              <drv:sustainedHighSpeedSegmentCount>\(route.sustainedHighSpeedSegmentCount)</drv:sustainedHighSpeedSegmentCount>
              <drv:stopCount>\(route.stopCount)</drv:stopCount>
              <drv:percentTimeStopped>\(number(route.fractionOfTimeStopped * 100))</drv:percentTimeStopped>
              <drv:sinuosity>\(number(route.sinuosity, decimals: 3))</drv:sinuosity>
              <drv:bearingChangeRateDegreesPerKilometre>\(number(route.bearingChangeRateDegreesPerKilometre))</drv:bearingChangeRateDegreesPerKilometre>
              <drv:elevationGainMetres>\(number(route.elevationGainMetres))</drv:elevationGainMetres>
              <drv:elevationLossMetres>\(number(route.elevationLossMetres))</drv:elevationLossMetres>
            </drv:stats>\(weatherXML)
          </extensions>
    """
  }

  private func weatherExtensionXML(for route: Route) -> String {
    guard route.startWeather != nil || route.endWeather != nil else { return "" }

    var lines = ["", "        <drv:weather>"]
    if let startWeather = route.startWeather {
      lines.append(weatherEntryXML(tag: "drv:departure", weather: startWeather))
    }
    if let endWeather = route.endWeather {
      lines.append(weatherEntryXML(tag: "drv:arrival", weather: endWeather))
    }
    lines.append("        </drv:weather>")
    return lines.joined(separator: "\n")
  }

  private func weatherEntryXML(tag: String, weather: Weather) -> String {
    """
            <\(tag)>
              <drv:description>\(xmlEscaped(weather.conditionDescription))</drv:description>
              <drv:temperatureCelsius>\(number(weather.temperatureCelsius))</drv:temperatureCelsius>
            </\(tag)>
    """
  }

  private func number(_ value: Double, decimals: Int = 1) -> String {
    String(format: "%.\(decimals)f", value)
  }

  private func xmlEscaped(_ string: String) -> String {
    string
      .replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
      .replacingOccurrences(of: "\"", with: "&quot;")
      .replacingOccurrences(of: "'", with: "&apos;")
  }
}
