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
    static let startDriveTitle = String(localized: "Start Drive")

    // MARK: - Lifecycle

    init(drive: Drive?, now: Date = .now, locale: Locale = .current) {
        guard let drive, drive.status == .recording else {
            isRecording = false
            title = String(localized: "Driveline")
            items = [
                Item(
                    title: String(localized: "Ready to start driving?"),
                    detail: String(localized: "Tap Start Drive to record your journey and see live stats here.")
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
        let (ascent, descent) = Self.elevationTotals(for: positions)
        let elevation = latest.flatMap { $0.verticalAccuracy >= 0 ? $0.altitude : nil }
        let accuracy = latest.flatMap {
            $0.horizontalAccuracy >= 0 && now.timeIntervalSince($0.timestamp) < Constants.Configuration.maxLocationAge
                ? $0.horizontalAccuracy : nil
        }
        let accuracyDisplay = accuracy.map { Self.length($0, locale: locale) }
        var recordingItems = [
            Item(title: String(localized: "Distance"),
                 detail: Measurement(value: distance, unit: UnitLength.meters).localizedDistanceString(locale: locale), symbolName: "point.topleft.down.to.point.bottomright.curvepath"),
            Item(title: drive.isWalk ? String(localized: "Walking time") : String(localized: "Driving time"), detail: duration.elapsedTimeString(), symbolName: "clock"),
            Item(title: String(localized: "Average speed"),
                 detail: Measurement(value: duration > 0 ? distance / duration : 0, unit: UnitSpeed.metersPerSecond)
                    .localizedSpeedString(locale: locale), symbolName: "speedometer", group: .speed)
        ]
        if !drive.isWalk {
            recordingItems.append(Self.topSpeedItem(for: drive, locale: locale))
        }
        recordingItems += [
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
        items = recordingItems
    }

    private static func topSpeedItem(for drive: Drive, locale: Locale) -> Item {
        Item(
            title: String(localized: "Top speed"),
            detail: Measurement(value: drive.maxSpeedMetresPerSecond, unit: UnitSpeed.metersPerSecond)
                .localizedSpeedString(locale: locale),
            symbolName: "flag.pattern.checkered",
            group: .speed
        )
    }

    // MARK: - Elevation

    private static func elevationTotals(for positions: [Position]) -> (ascent: Double, descent: Double) {
        var ascent = 0.0
        var descent = 0.0
        for (previous, current) in zip(positions, positions.dropFirst()) {
            guard previous.verticalAccuracy >= 0, current.verticalAccuracy >= 0 else { continue }
            let change = current.altitude - previous.altitude
            ascent += max(0, change)
            descent += max(0, -change)
        }
        return (ascent, descent)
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
