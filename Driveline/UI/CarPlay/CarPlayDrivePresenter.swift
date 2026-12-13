//
//  CarPlayDrivePresenter.swift
//  Driveline
//
//  Created by Damien Glancy on 13/12/2026.
//

import Foundation

@MainActor
struct CarPlayDrivePresenter {

    // MARK: - Types

    enum StatGroup {
        case journey, speed, elevation, location
    }

    struct Item: Equatable {
        let title: String
        let detail: String
        var symbolName: String = "car.fill"
        var group: StatGroup = .journey

        var gridTitleVariants: [String] {
            [String(localized: "\(detail)\n\(title)", comment: "CarPlay stat tile: value above its label")]
        }
    }

    // MARK: - Properties

    let isRecording: Bool
    let title: String
    let items: [Item]

    static let endDriveTitle = String(localized: "End Drive")

    // MARK: - Lifecycle

    init(drive: Drive?, now: Date = .now, locale: Locale = .current) {
        guard let drive, drive.status == .recording else {
            isRecording = false
            title = String(localized: "Driveline")
            items = [
                Item(
                    title: String(localized: "No active drive"),
                    detail: String(localized: "Start a drive on your iPhone or with your recording automation.")
                )
            ]
            return
        }

        isRecording = true
        title = String(localized: "Driveline")
        let duration = max(0, now.timeIntervalSince(drive.startedAt))
        let distance = drive.accumulatedDistanceMetres
        let positions = drive.orderedPositions
        let latest = positions.last
        let ascent = zip(positions, positions.dropFirst()).reduce(0.0) { total, pair in
            guard pair.0.verticalAccuracy >= 0, pair.1.verticalAccuracy >= 0 else { return total }
            return total + max(0, pair.1.altitude - pair.0.altitude)
        }
        let descent = zip(positions, positions.dropFirst()).reduce(0.0) { total, pair in
            guard pair.0.verticalAccuracy >= 0, pair.1.verticalAccuracy >= 0 else { return total }
            return total + max(0, pair.0.altitude - pair.1.altitude)
        }
        let elevation = latest.flatMap { $0.verticalAccuracy >= 0 ? $0.altitude : nil }
        let accuracy = latest.flatMap {
            $0.horizontalAccuracy >= 0 && now.timeIntervalSince($0.timestamp) < Constants.Configuration.maxLocationAge
                ? $0.horizontalAccuracy : nil
        }
        let accuracyDisplay = accuracy.map { Self.length($0, locale: locale) }
        items = [
            Item(title: String(localized: "Distance"),
                 detail: Measurement(value: distance, unit: UnitLength.meters).localizedDistanceString(locale: locale), symbolName: "point.topleft.down.to.point.bottomright.curvepath"),
            Item(title: String(localized: "Driving time"), detail: duration.elapsedTimeString(), symbolName: "clock"),
            Item(title: String(localized: "Average speed"),
                 detail: Measurement(value: duration > 0 ? distance / duration : 0, unit: UnitSpeed.metersPerSecond)
                    .localizedSpeedString(locale: locale), symbolName: "speedometer", group: .speed),
            Item(title: String(localized: "Top speed"),
                 detail: Measurement(value: drive.maxSpeedMetresPerSecond, unit: UnitSpeed.metersPerSecond)
                    .localizedSpeedString(locale: locale), symbolName: "flag.pattern.checkered", group: .speed),
            Item(title: String(localized: "Elevation"),
                 detail: elevation.map { Self.length($0, locale: locale) } ?? Constants.App.dashString, symbolName: "mountain.2", group: .elevation),
            Item(title: String(localized: "Ascended"),
                 detail: positions.contains { $0.verticalAccuracy >= 0 }
                    ? Self.length(ascent, locale: locale) : Constants.App.dashString, symbolName: "arrow.up.right", group: .elevation),
            Item(title: String(localized: "Descended"),
                 detail: positions.contains { $0.verticalAccuracy >= 0 }
                    ? Self.length(descent, locale: locale) : Constants.App.dashString, symbolName: "arrow.down.right", group: .elevation),
            Item(title: String(localized: "GPS accuracy"),
                 detail: accuracyDisplay.map { String(localized: "± \($0)") } ?? Constants.App.dashString, symbolName: "location", group: .location)
        ]
    }

    // MARK: - Formatting

    private static func length(_ metres: Double, locale: Locale) -> String {
        let unit: UnitLength = locale.measurementSystem == .metric ? .meters : .feet
        let formatter = MeasurementFormatter()
        formatter.locale = locale
        formatter.unitOptions = .providedUnit
        formatter.numberFormatter.maximumFractionDigits = 0
        return formatter.string(from: Measurement(value: metres, unit: UnitLength.meters).converted(to: unit))
    }
}
