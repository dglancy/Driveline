//
//  DrivelineUITests.swift
//  DrivelineUITests
//
//  Created by Damien Glancy on 30/05/2026.
//

import XCTest

final class DrivelineNavigationUITests: BaseXCTestCase {
  
  // MARK: - Tests
  
  @MainActor
  func testNoRecordingsEmptyScreen() throws {
    XCTAssertTrue(app.navigationBars["Routes"].waitForExistence(timeout: 5))
    
    XCTAssertTrue(app.staticTexts["No Recordings"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Your recorded drives and walks will appear here."].exists)
    
    XCTAssertTrue(app.buttons["NewDriveButton"].exists)
  }
  
  @MainActor
  func testScopedEmptyStatesStartMatchingRecordingDirectly() {
    let picker = app.segmentedControls.firstMatch
    let record = app.buttons["EmptyStateRecordButton"]
    let finish = app.buttons["FinishDriveButton"]

    picker.buttons["Walks"].tap()
    XCTAssertTrue(app.staticTexts["No Walks"].waitForExistence(timeout: 5))
    record.tap()
    app.tap()
    XCTAssertTrue(finish.waitForExistence(timeout: 5))
    XCTAssertEqual(finish.label, "Finish Walk")
    finish.tap()

    XCTAssertTrue(picker.waitForExistence(timeout: 5))
    picker.buttons["Drives"].tap()
    XCTAssertTrue(app.staticTexts["No Drives"].waitForExistence(timeout: 5))
    record.tap()
    XCTAssertTrue(finish.waitForExistence(timeout: 5))
    XCTAssertEqual(finish.label, "Finish Drive")
  }

  @MainActor
  func testShowRecordScreenFromEmptyScreen() throws {
    navigatePastEmptyState()
    app.buttons["FinishDriveButton"].tap()
    XCTAssertTrue(app.navigationBars["Routes"].waitForExistence(timeout: 5))
  }
}
