//
//  RouteDetailPresenterTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 16/06/2026.
//

@testable import Driveline
import CoreLocation
import Foundation
import Testing

@Suite("RouteDetailPresenter")
@MainActor
struct RouteDetailPresenterTests {

  // MARK: - Basic Properties

  @Test
  func shareLabelsUseFriendlyFormatNames() {
    #expect(RouteDetailPresenter.shareImageLabel == "Share as Image")
    #expect(RouteDetailPresenter.shareVideoLabel == "Share as Video")
  }

  @Test
  func exportProgressFormatsAsPercentage() {
    #expect(RouteDetailPresenter.exportProgress(0) == "0%")
    #expect(RouteDetailPresenter.exportProgress(0.42) == "42%")
    #expect(RouteDetailPresenter.exportProgress(1) == "100%")
  }

  @Test
  func nameReturnsDriveDisplayName() {
    let presenter = RouteDetailPresenter(route: makeDrive(name: "Dublin to Cork"))
    #expect(presenter.name == "Dublin to Cork")
  }

  @Test
  func dateStringMatchesDriveStartedAtLongDateString() {
    let drive = makeDrive()
    let presenter = RouteDetailPresenter(route: drive)
    #expect(presenter.dateString == drive.startedAt.longDateString())
  }

  @Test
  func startPlaceReturnsDriveStartPlaceName() {
    let drive = makeDrive()
    drive.startPlaceName = "Home"
    let presenter = RouteDetailPresenter(route: drive)
    #expect(presenter.startPlace == "Home")
  }

  @Test
  func endPlaceReturnsDriveEndPlaceName() {
    let drive = makeDrive()
    drive.endPlaceName = "Office"
    let presenter = RouteDetailPresenter(route: drive)
    #expect(presenter.endPlace == "Office")
  }

  @Test
  func startPlaceIsNilWhenNotSet() {
    let presenter = RouteDetailPresenter(route: makeDrive())
    #expect(presenter.startPlace == nil)
  }

  @Test
  func endPlaceIsNilWhenNotSet() {
    let presenter = RouteDetailPresenter(route: makeDrive())
    #expect(presenter.endPlace == nil)
  }

  @Test
  func departureTimeMatchesDriveStartedAtClockString() {
    let drive = makeDrive()
    let presenter = RouteDetailPresenter(route: drive)
    #expect(presenter.departureTime == drive.startedAt.clockString())
  }

  @Test
  func arrivalTimeIsNilWhenDriveHasNoEndDate() {
    let drive = makeDrive()
    drive.endedAt = nil
    let presenter = RouteDetailPresenter(route: drive)
    #expect(presenter.arrivalTime == nil)
  }

  @Test
  func arrivalTimeMatchesDriveEndedAtClockString() {
    let drive = makeDrive()
    let presenter = RouteDetailPresenter(route: drive)
    #expect(presenter.arrivalTime == drive.endedAt?.clockString())
  }

  // MARK: - Odometer

  @Test
  func formatsBothOdometerReadingsUsingRouteDistanceUnits() {
    let drive = makeDrive()
    drive.status = .finished
    drive.accumulatedDistanceMetres = 2_500
    drive.startOdometerMetres = 54_292_400
    drive.endOdometerMetres = 54_294_100
    let presenter = RouteDetailPresenter(route: drive)

    #expect(presenter.showsOdometer)
    #expect(presenter.startOdometer == Measurement(value: 54_292_400, unit: UnitLength.meters).localizedOdometerString())
    #expect(presenter.endOdometer == Measurement(value: 54_294_100, unit: UnitLength.meters).localizedOdometerString())
  }

  @Test
  func estimatesMissingArrivalFromDepartureAndRecordedDistance() {
    let drive = makeDrive()
    drive.status = .finished
    drive.startOdometerMetres = 54_292_400
    drive.accumulatedDistanceMetres = 2_500
    let reading = Measurement(value: 54_294_900, unit: UnitLength.meters).localizedOdometerString()

    #expect(RouteDetailPresenter(route: drive).endOdometer == reading)
    #expect(drive.endOdometerMetres == nil)
  }

  @Test
  func doesNotEstimateArrivalWhileStillRecording() {
    let drive = makeDrive()
    drive.startOdometerMetres = 54_292_400
    drive.accumulatedDistanceMetres = 2_500

    #expect(RouteDetailPresenter(route: drive).endOdometer == String(localized: "Unavailable"))
  }

  @Test
  func showsUnavailableForMissingOdometerReading() {
    let drive = makeDrive()
    drive.status = .finished
    drive.startOdometerMetres = 54_292_400
    let presenter = RouteDetailPresenter(route: drive)

    #expect(presenter.showsOdometer)
    #expect(presenter.endOdometer == String(localized: "Unavailable"))
  }

  @Test
  func showsOdometerWithOnlyAnArrivalReading() {
    let drive = makeDrive()
    drive.endOdometerMetres = 54_294_100
    let presenter = RouteDetailPresenter(route: drive)

    #expect(presenter.showsOdometer)
    #expect(presenter.startOdometer == String(localized: "Unavailable"))
  }

  @Test
  func hidesOdometerWhenBothReadingsAreMissing() {
    #expect(!RouteDetailPresenter(route: makeDrive()).showsOdometer)
  }

  @Test
  func hidesOdometerForWalks() {
    let walk = makeDrive()
    walk.category = .walk
    walk.startOdometerMetres = 54_292_400

    #expect(!RouteDetailPresenter(route: walk).showsOdometer)
  }

  // MARK: - Category

  @Test
  func categoryDisplayNameIsNilWhenCategoryIsNone() {
    let presenter = RouteDetailPresenter(route: makeDrive())
    #expect(presenter.categoryDisplayName == nil)
  }

  @Test(arguments: [Route.Category.errand, .urban, .roadTrip, .scenic, .mixed, .walk])
  func categoryDisplayNameMatchesRouteCategory(category: Route.Category) {
    let drive = makeDrive()
    drive.category = category
    let presenter = RouteDetailPresenter(route: drive)
    #expect(presenter.categoryDisplayName == category.displayName)
  }

  @Test
  func triggerDisplayNameMatchesDriveTrigger() {
    let presenter = RouteDetailPresenter(route: makeDrive())
    #expect(presenter.triggerDisplayName == Drive.RecordingTrigger.manual.displayName)
  }

  @Test
  func locationSourceIsNilWhenAllPositionsAreUnknown() {
    let drive = makeDrive()
    let legacyPosition = makePosition(locationSource: .unknown)
    legacyPosition.locationSource = nil
    drive.positions = [legacyPosition]
    #expect(RouteDetailPresenter(route: drive).locationSourceDisplayName == nil)
  }

  @Test
  func locationSourceIsPhoneWhenAtLeastOnePositionIsFromPhone() {
    let drive = makeDrive()
    drive.positions = [makePosition(locationSource: .unknown), makePosition(locationSource: .phone)]
    #expect(RouteDetailPresenter(route: drive).locationSourceDisplayName == "Phone")
  }

  @Test
  func locationSourceIsCarPlayWhenAnyPositionIsFromCarPlay() {
    let drive = makeDrive()
    drive.positions = [makePosition(locationSource: .phone), makePosition(locationSource: .carPlay)]
    #expect(RouteDetailPresenter(route: drive).locationSourceDisplayName == "CarPlay")
  }

  // MARK: - Route-Derived Formatting

  @Test
  func trackPointsFormatsCount() {
    let presenter = RouteDetailPresenter(route: makeDrive())
    #expect(presenter.trackPoints(count: 0) == "0")
    #expect(presenter.trackPoints(count: 42) == "42")
  }

  @Test
  func topSpeedMatchesLocalizedSpeedString() {
    let presenter = RouteDetailPresenter(route: makeDrive())
    let speed: CLLocationSpeed = 14
    let expected = Measurement(value: speed, unit: UnitSpeed.metersPerSecond).localizedSpeedString()
    #expect(presenter.topSpeed(maxSpeedMPS: speed) == expected)
  }

  // MARK: - Weather

  @Test
  func weatherRowsAreAbsentWithoutReadings() {
    let presenter = RouteDetailPresenter(route: makeDrive())
    #expect(presenter.startWeather == nil)
    #expect(presenter.endWeather == nil)
  }

  @Test
  func weatherRowsUseTheMatchingEndpoint() throws {
    let drive = makeDrive()
    let start = Weather(temperatureCelsius: 20, conditionDescription: "Sunny", symbolName: "sun.max.fill", type: .start)
    let end = Weather(temperatureCelsius: 10, conditionDescription: "Cloudy", symbolName: "cloud.fill", type: .end)
    drive.weatherReadings = [end]
    let presenter = RouteDetailPresenter(route: drive)
    #expect(presenter.startWeather == nil)
    let arrival = try #require(presenter.endWeather)
    #expect(arrival.symbol == end.symbolName)
    #expect(arrival.condition == end.conditionDescription)
    #expect(arrival.subtitle == String(localized: "At Arrival"))
    #expect(!arrival.temperature.isEmpty)

    drive.weatherReadings = [end, start]
    let departure = try #require(presenter.startWeather)
    #expect(departure.symbol == start.symbolName)
    #expect(departure.condition == start.conditionDescription)
    #expect(departure.subtitle == String(localized: "At Departure"))
    #expect(!departure.temperature.isEmpty)
    #expect(departure.temperature != arrival.temperature)
  }

  // MARK: - Stats delegation to RouteStatsPresenter

  @Test
  func distanceValueAndUnitMatchStatsPresenter() {
    let drive = makeDrive()
    let stats = RouteStatsPresenter(route: drive)
    #expect(stats.distanceValue == RouteStatsPresenter(route: drive).distanceValue)
    #expect(stats.distanceUnit == RouteStatsPresenter(route: drive).distanceUnit)
  }

  // MARK: - Route Accessibility

  @Test
  func routeAccessibilityLabelIncludesBothPlacesAndDistance() {
    let drive = makeDrive()
    drive.startPlaceName = "Home"
    drive.endPlaceName = "Office"
    let presenter = RouteDetailPresenter(route: drive)
    let label = presenter.routeAccessibilityLabel
    let distance = RouteStatsPresenter(route: drive).distanceValue
    #expect(label.contains("Home"))
    #expect(label.contains("Office"))
    #expect(label.contains(distance))
  }

  @Test
  func routeAccessibilityLabelUsesFromFormWhenOnlyStartSet() {
    let drive = makeDrive()
    drive.startPlaceName = "Home"
    drive.endPlaceName = nil
    let presenter = RouteDetailPresenter(route: drive)
    let label = presenter.routeAccessibilityLabel
    #expect(label.contains("Home"))
    #expect(label.contains(RouteStatsPresenter(route: drive).distanceValue))
  }

  @Test
  func routeAccessibilityLabelUsesToFormWhenOnlyEndSet() {
    let drive = makeDrive()
    drive.startPlaceName = nil
    drive.endPlaceName = "Office"
    let presenter = RouteDetailPresenter(route: drive)
    let label = presenter.routeAccessibilityLabel
    #expect(label.contains("Office"))
    #expect(label.contains(RouteStatsPresenter(route: drive).distanceValue))
  }

  @Test
  func routeAccessibilityLabelOmitsPlacesWhenNeitherSet() {
    let drive = makeDrive()
    drive.startPlaceName = nil
    drive.endPlaceName = nil
    let presenter = RouteDetailPresenter(route: drive)
    let label = presenter.routeAccessibilityLabel
    #expect(label.contains(RouteStatsPresenter(route: drive).distanceValue))
  }

  // MARK: - Helpers

  private func makeDrive(name: String = "Test Drive") -> Drive {
    let drive = Drive(name: name)
    drive.startedAt = Date(timeIntervalSinceReferenceDate: 0)
    drive.endedAt = Date(timeIntervalSinceReferenceDate: 3600)
    return drive
  }

  private func makePosition(locationSource: Position.LocationSource) -> Position {
    Position(
      latitude: 0,
      longitude: 0,
      altitude: 0,
      horizontalAccuracy: 1,
      verticalAccuracy: 1,
      course: 0,
      courseAccuracy: 1,
      speed: 0,
      speedAccuracy: 1,
      locationSource: locationSource
    )
  }
}
