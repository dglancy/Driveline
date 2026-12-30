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
    XCTAssertTrue(app.navigationBars["Drives"].waitForExistence(timeout: 5))
    
    XCTAssertTrue(app.staticTexts["No Recordings"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Your recorded drives and walks will appear here."].exists)
    
    XCTAssertTrue(app.buttons["NewDriveButton"].exists)
  }
  
  @MainActor
  func testShowRecordScreenFromEmptyScreen() throws {
    navigatePastEmptyState()
    app.buttons["FinishDriveButton"].tap()
    XCTAssertTrue(app.navigationBars["Drives"].waitForExistence(timeout: 5))
  }
}
