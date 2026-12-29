//
//  HomeViewUITests.swift
//  Driveline
//
//  Created by Damien Glancy on 14/06/2026.
//

import XCTest

final class HomeScreenUITests: BaseXCTestCase {
  
  // MARK: - Tests
  
  @MainActor
  func testHomeScreen() throws {
    navigateToHomeScreen()

    XCTAssertTrue(app.buttons["NewDriveButton"].exists)
    XCTAssertTrue(app.buttons["More options"].exists)
    XCTAssertTrue(
      app.searchFields["Search"].exists || app.buttons["Search"].exists
    )
  }

  @MainActor
  func testFreshLandscapeLaunchShowsBothSplitViewColumns() throws {
    let originalOrientation = XCUIDevice.shared.orientation
    defer { XCUIDevice.shared.orientation = originalOrientation }

    app.terminate()
    XCUIDevice.shared.orientation = .landscapeLeft
    app.launch()

    try requireExpandedWindow()

    XCTAssertTrue(app.buttons["NewDriveButton"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Select a Drive"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testSelectingDriveShowsDetailAndReturnsToList() throws {
    navigateToHomeScreen()

    app.buttons["Drive row 0"].tap()

    XCTAssertTrue(app.buttons["Edit Drive Details"].waitForExistence(timeout: 5))
    app.buttons["Back"].tap()
    XCTAssertTrue(app.navigationBars["Drives"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testDriveDetailToolbarSurvivesWindowResize() throws {
    let originalOrientation = XCUIDevice.shared.orientation
    defer { XCUIDevice.shared.orientation = originalOrientation }

    XCUIDevice.shared.orientation = .portrait
    navigateToHomeScreen()

    app.buttons["Drive row 0"].tap()

    XCTAssertTrue(app.buttons["Edit Drive Details"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Full screen map"].exists)
    XCTAssertTrue(app.buttons["Delete Drive"].exists)

    XCUIDevice.shared.orientation = .landscapeLeft

    XCTAssertTrue(app.buttons["Edit Drive Details"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Full screen map"].exists)
    XCTAssertTrue(app.buttons["Delete Drive"].exists)
  }

  @MainActor
  func testFullScreenMapCoversSplitViewInLandscape() throws {
    let originalOrientation = XCUIDevice.shared.orientation
    defer { XCUIDevice.shared.orientation = originalOrientation }

    XCUIDevice.shared.orientation = .portrait
    if app.buttons["Show Sidebar"].waitForExistence(timeout: 2) {
      app.buttons["Show Sidebar"].tap()
    }
    navigateToHomeScreen()
    app.buttons["Drive row 0"].tap()

    let fullScreenMapButton = app.buttons["Full screen map"]
    XCTAssertTrue(fullScreenMapButton.waitForExistence(timeout: 5))
    XCUIDevice.shared.orientation = .landscapeLeft
    XCTAssertTrue(fullScreenMapButton.waitForExistence(timeout: 5))
    try requireExpandedWindow()
    fullScreenMapButton.tap()

    let backButton = app.buttons["Back"]
    let driveRow = app.buttons["Drive row 0"]
    XCTAssertTrue(backButton.waitForExistence(timeout: 5))
    XCTAssertFalse(driveRow.isHittable)

    backButton.tap()

    expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: driveRow)
    waitForExpectations(timeout: 5)
  }

  @MainActor
  func testFullScreenMapKeepsManuallyHiddenSplitViewHiddenOnReturn() throws {
    let originalOrientation = XCUIDevice.shared.orientation
    defer { XCUIDevice.shared.orientation = originalOrientation }

    XCUIDevice.shared.orientation = .portrait
    if app.buttons["Show Sidebar"].waitForExistence(timeout: 2) {
      app.buttons["Show Sidebar"].tap()
    }
    navigateToHomeScreen()
    app.buttons["Drive row 0"].tap()

    XCUIDevice.shared.orientation = .landscapeLeft
    try requireExpandedWindow()
    let hideSidebarButton = app.buttons["Hide Sidebar"]
    XCTAssertTrue(hideSidebarButton.waitForExistence(timeout: 5))
    hideSidebarButton.tap()

    let driveRow = app.buttons["Drive row 0"]
    XCTAssertTrue(app.buttons["Show Sidebar"].waitForExistence(timeout: 5))
    XCTAssertFalse(driveRow.isHittable)

    let fullScreenMapButton = app.buttons["Full screen map"]
    XCTAssertTrue(fullScreenMapButton.waitForExistence(timeout: 5))
    fullScreenMapButton.tap()

    let backButton = app.buttons["Back"]
    XCTAssertTrue(backButton.waitForExistence(timeout: 5))
    backButton.tap()

    XCTAssertFalse(driveRow.isHittable)
    XCTAssertTrue(app.buttons["Show Sidebar"].waitForExistence(timeout: 5))
  }
  
  @MainActor
  func testMergeSheetShowsContentOnFirstPresentation() throws {
    navigateToHomeScreen()

    app.buttons["NewDriveButton"].tap()
    XCTAssertTrue(app.buttons["FinishDriveButton"].waitForExistence(timeout: 5))
    app.buttons["FinishDriveButton"].tap()

    app.buttons["More options"].tap()
    app.buttons["Select Drives"].tap()
    app.buttons["Drive row 0"].tap()
    app.buttons["Drive row 1"].tap()
    app.buttons["Actions"].tap()
    app.buttons["Merge"].tap()

    XCTAssertTrue(app.navigationBars["Merge Drives"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Order"].exists)
    XCTAssertTrue(app.textFields["Drive name"].exists)
  }

  @MainActor
  func testDuplicateSelectedDriveReturnsToListWithCopy() {
    navigateToHomeScreen()

    app.buttons["More options"].tap()
    app.buttons["Select Drives"].tap()
    let actions = app.buttons["Actions"]
    let drive = app.buttons["Drive row 0"]
    XCTAssertTrue(drive.waitForExistence(timeout: 5))
    XCTAssertFalse(actions.isEnabled)

    drive.tap()
    XCTAssertTrue(app.staticTexts["1 selected"].exists)
    drive.tap()
    XCTAssertFalse(actions.isEnabled)
    drive.tap()

    actions.tap()
    app.buttons["Duplicate"].tap()

    let copy = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Copy of ")).firstMatch
    XCTAssertTrue(copy.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["More options"].exists)
  }

  @MainActor
  func testSearchNoResults() throws {
    navigateToHomeScreen()
    
    let searchField = activateSearch()
    searchField.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
    searchField.typeText("Nothing will be found")

    XCTAssertTrue(app.staticTexts["No Results for \u{201C}Nothing will be found\u{201D}"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Check the spelling or try a new search."].exists)
    
    XCTAssertTrue(app.buttons["Clear text"].exists)
    XCTAssertTrue(app.buttons["close"].exists)
  }

  // MARK: - Helpers

  @MainActor
  private func requireExpandedWindow() throws {
    try XCTSkipUnless(
      app.frame.width > app.frame.height,
      "Requires an expanded iPhone Duo window"
    )
  }

  @MainActor
  private func activateSearch() -> XCUIElement {
    let searchField = app.searchFields["Search"]
    guard !searchField.exists else { return searchField }

    let searchButton = app.buttons["Search"]
    XCTAssertTrue(searchButton.exists)
    searchButton.tap()
    XCTAssertTrue(searchField.waitForExistence(timeout: 5))
    return searchField
  }
  
}
