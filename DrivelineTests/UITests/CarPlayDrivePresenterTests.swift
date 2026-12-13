//
//  CarPlayDrivePresenterTests.swift
//  Driveline
//
//  Created by Damien Glancy on 13/12/2026.
//

import Foundation
import Testing
@testable import Driveline

@MainActor
struct CarPlayDrivePresenterTests {

    // MARK: - Tests

    @Test
    func idleAndFinishedDrivesDoNotShowRecordingStats() {
        let idle = CarPlayDrivePresenter(drive: nil)
        #expect(!idle.isRecording)
        #expect(idle.items.count == 1)
        let drive = Drive()
        drive.status = .finished
        #expect(CarPlayDrivePresenter(drive: drive).items == idle.items)
    }

    @Test
    func recordingShowsEightStatsFromAccumulatedDistanceAndOrderedPositions() {
        let now = Date()
        let drive = Drive()
        drive.startedAt = now.addingTimeInterval(-3600)
        drive.accumulatedDistanceMetres = 12_000
        drive.positions = [
            position(at: now, altitude: 115),
            position(at: now.addingTimeInterval(-20), altitude: 100),
            position(at: now.addingTimeInterval(-10), altitude: 120)
        ]
        let presenter = CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_IE"))
        #expect(presenter.isRecording)
        #expect(presenter.items.count == 8)
        #expect(presenter.items[0].detail.contains("12.0"))
        #expect(presenter.items[1].detail == TimeInterval(3600).elapsedTimeString())
        #expect(presenter.items[2].detail.contains("12"))
        #expect(presenter.items[4].detail == "115 m")
        #expect(presenter.items[5].detail == "20 m")
        #expect(presenter.items[6].title == String(localized: "Descended"))
        #expect(presenter.items[6].detail == "5 m")
        #expect(presenter.items[7].detail.contains("3 m"))
    }

    @Test
    func missingOrInvalidGPSDataUsesPlaceholders() {
        let now = Date()
        let drive = Drive()
        var presenter = CarPlayDrivePresenter(drive: drive, now: now)
        #expect(presenter.items.suffix(4).allSatisfy { $0.detail == Constants.App.dashString })
        let invalid = position(at: now, altitude: 100)
        invalid.verticalAccuracy = -1
        invalid.horizontalAccuracy = -1
        drive.positions = [invalid]
        presenter = CarPlayDrivePresenter(drive: drive, now: now)
        #expect(presenter.items.suffix(4).allSatisfy { $0.detail == Constants.App.dashString })
    }

    @Test
    func staleAccuracyIsNotShownAsLive() {
        let now = Date()
        let drive = Drive()
        drive.positions = [position(at: now.addingTimeInterval(-3600), altitude: 100)]
        #expect(CarPlayDrivePresenter(drive: drive, now: now).items[7].detail == Constants.App.dashString)
    }

    @Test
    func imperialLocaleUsesMilesAndFeet() {
        let now = Date()
        let drive = Drive()
        drive.startedAt = now.addingTimeInterval(-3600)
        drive.accumulatedDistanceMetres = 1609.344
        drive.positions = [position(at: now, altitude: 30.48)]
        let presenter = CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_US"))
        #expect(presenter.items[0].detail.contains("mi"))
        #expect(presenter.items[2].detail.contains("mph"))
        #expect(presenter.items[4].detail == "100 ft")
    }

    @Test
    func futureStartTimeDoesNotProduceNegativeDurationOrInfiniteSpeed() {
        let now = Date()
        let drive = Drive()
        drive.startedAt = now.addingTimeInterval(60)
        drive.accumulatedDistanceMetres = 100
        let presenter = CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_IE"))
        #expect(presenter.items[1].detail == TimeInterval(0).elapsedTimeString())
        #expect(presenter.items[2].detail == "0 km/h")
    }

    @Test
    func topSpeedUsesHighestValidRecordedSpeedAndLocalizedUnits() {
        let now = Date()
        let drive = Drive()
        let slow = position(at: now, altitude: 0)
        slow.speed = 10
        let fast = position(at: now.addingTimeInterval(-10), altitude: 0)
        fast.speed = 20
        let invalid = position(at: now.addingTimeInterval(-20), altitude: 0)
        invalid.speed = -1
        drive.positions = [slow, invalid, fast]
        let metric = CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_IE"))
        let imperial = CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_US"))
        #expect(metric.items[3].title == String(localized: "Top speed"))
        #expect(metric.items[2].symbolName == "speedometer")
        #expect(metric.items[3].symbolName == "flag.pattern.checkered")
        #expect(metric.items[3].detail == "72 km/h")
        #expect(imperial.items[3].detail == "45 mph")
        #expect(metric.items[5].title == String(localized: "Ascended"))
        drive.positions = [invalid]
        #expect(CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_IE")).items[3].detail == "0 km/h")
        drive.positions = []
        #expect(CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_IE")).items[3].detail == "0 km/h")
    }

    @Test
    func descentAccumulatesDropsAndIgnoresInvalidElevationSegments() {
        let now = Date()
        let drive = Drive()
        let invalid = position(at: now.addingTimeInterval(-10), altitude: -500)
        invalid.verticalAccuracy = -1
        drive.positions = [
            position(at: now.addingTimeInterval(-50), altitude: 100),
            position(at: now.addingTimeInterval(-40), altitude: 69.52),
            position(at: now.addingTimeInterval(-30), altitude: 100),
            position(at: now.addingTimeInterval(-20), altitude: 69.52),
            invalid,
            position(at: now, altitude: 0)
        ]
        let metric = CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_IE"))
        let imperial = CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_US"))
        #expect(metric.items[6].detail == "61 m")
        #expect(imperial.items[6].detail == "200 ft")
        drive.positions = [position(at: now, altitude: 100)]
        #expect(CarPlayDrivePresenter(drive: drive, now: now, locale: Locale(identifier: "en_IE")).items[6].detail == "0 m")
    }

    @Test
    func relatedStatsShareColorGroups() {
        let presenter = CarPlayDrivePresenter(drive: Drive())
        #expect(presenter.items.map(\.group) == [
            .journey, .journey, .speed, .speed, .elevation, .elevation, .elevation, .location
        ])
    }

    // MARK: - Helpers

    private func position(at date: Date, altitude: Double) -> Position {
        Position(timestamp: date, latitude: 0, longitude: 0, altitude: altitude,
                 horizontalAccuracy: 3, verticalAccuracy: 1, course: 0, courseAccuracy: 0,
                 speed: 0, speedAccuracy: 0)
    }
}
