//
//  RecordingScreenUITests.swift
//  Driveline
//
//  Created by Damien Glancy on 14/06/2026.
//

import XCTest

final class RecordingScreenUITests: BaseXCTestCase {
  
  // MARK: - Tests
  
  @MainActor
  func testWalkRecordingAndActivityFilters() {
    navigateToHomeScreen()
    app.buttons["NewDriveButton"].tap()
    app.buttons["Start Walk"].tap()

    let finishButton = app.buttons["FinishDriveButton"]
    XCTAssertTrue(finishButton.waitForExistence(timeout: 5))
    XCTAssertEqual(finishButton.label, "Finish Walk")
    for _ in 0..<3 where !finishButton.isHittable {
      app.scrollViews.firstMatch.swipeUp()
    }
    finishButton.tap()

    let picker = app.segmentedControls.firstMatch
    XCTAssertTrue(picker.waitForExistence(timeout: 5))
    picker.buttons["Walks"].tap()
    XCTAssertTrue(picker.buttons["Walks"].isSelected)
    XCTAssertTrue(app.buttons["Drive row 0"].exists)
    picker.buttons["Drives"].tap()
    XCTAssertTrue(picker.buttons["Drives"].isSelected)
    XCTAssertTrue(app.buttons["Drive row 0"].exists)
    picker.buttons["All"].tap()
    XCTAssertTrue(picker.buttons["All"].isSelected)
  }

  @MainActor
  func testShowRecordScreen() throws {
    let finishButton = app.buttons["FinishDriveButton"]
    if finishButton.exists {
      for _ in 0..<3 where !finishButton.isHittable {
        app.scrollViews.firstMatch.swipeUp()
      }
      finishButton.tap()
      XCTAssertTrue(app.navigationBars["Routes"].waitForExistence(timeout: 5))
    }

    let beforeStart = Date.now
    navigatePastEmptyState()
    
    let recordingBanner = app.staticTexts["RecordingBanner"]
    XCTAssertTrue(recordingBanner.waitForExistence(timeout: 5))
    XCTAssertEqual(recordingBanner.label, "Recording in progress")
    let afterStart = Date.now
    
    XCTAssertEqual(app.staticTexts["ElapsedTime"].label, "Elapsed time")
    
    XCTAssertEqual(app.staticTexts["DistanceValue"].label, "0.0")
    let expectedDistanceUnit = Locale.current.measurementSystem == .metric ? "km" : "mi"
    XCTAssertEqual(app.staticTexts["DistanceUnit"].label, expectedDistanceUnit)
    
    XCTAssertTrue(app.staticTexts["PositionsCountValue"].exists)
    XCTAssertEqual(app.staticTexts["PositionCountLabel"].label, "logged")
    
    let expectedStartedAtValues = [beforeStart, afterStart].map {
      $0.formatted(.dateTime.hour().minute().locale(.current))
    }
    XCTAssertTrue(expectedStartedAtValues.contains(app.staticTexts["DriveStartedAtValue"].label))
    XCTAssertEqual(app.staticTexts["DriveStartedAtLabel"].label, "started")
    
    XCTAssertEqual(app.staticTexts["BatteryExplanation"].label, "Running in the background to save battery. Your full drive map appears here when the drive ends.")
    
    for _ in 0..<3 where !finishButton.isHittable {
      app.scrollViews.firstMatch.swipeUp()
    }
    let fuelStopButton = app.buttons["RecordingLogFuelStop"]
    XCTAssertTrue(fuelStopButton.isHittable)
    XCTAssertEqual(fuelStopButton.label, "Add Fuel Stop")
    let gapAfterBatteryText = fuelStopButton.frame.minY - app.staticTexts["BatteryExplanation"].frame.maxY
    XCTAssertGreaterThan(gapAfterBatteryText, 0)
    XCTAssertLessThanOrEqual(gapAfterBatteryText, 40)
    XCTAssertGreaterThanOrEqual(finishButton.frame.minY - fuelStopButton.frame.maxY, 20)
    XCTAssertEqual(fuelStopButton.frame.midX, finishButton.frame.midX, accuracy: 1)

    XCTAssertEqual(finishButton.label, "Finish Drive")
    XCTAssertTrue(finishButton.isHittable)
    finishButton.tap()
    
    XCTAssertTrue(app.navigationBars["Routes"].waitForExistence(timeout: 5))
  }
}
