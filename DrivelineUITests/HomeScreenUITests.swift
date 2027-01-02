//
//  HomeViewUITests.swift
//  Driveline
//
//  Created by Damien Glancy on 14/06/2026.
//

import XCTest

final class HomeScreenUITests: BaseXCTestCase {
  
  override var launchesAutomatically: Bool { false }

  private func launchHome(_ fixture: String = "-seed-drive") {
    app.launchArguments.append(fixture)
    app.launch()
  }

  // MARK: - Tests
  
  @MainActor
  func testHomeScreen() throws {
    launchHome()

    let record = app.buttons["NewDriveButton"]
    let fuelLog = app.buttons["OpenFuelLog"]
    let moreOptions = app.buttons["More options"]
    XCTAssertTrue(record.isHittable)
    XCTAssertTrue(fuelLog.isHittable)
    XCTAssertTrue(moreOptions.isHittable)
    XCTAssertLessThan(record.frame.midX, fuelLog.frame.midX)
    XCTAssertLessThan(fuelLog.frame.midX, moreOptions.frame.midX)
    XCTAssertFalse(app.buttons["LogFuelStop"].exists)
    XCTAssertTrue(
      app.searchFields["Search"].exists || app.buttons["Search"].exists
    )
  }

  @MainActor
  func testFuelLogAllowsManualEntryAndHidesDoneDuringSelection() {
    launchHome()
    openFuelLog()
    let log = app.navigationBars["Fuel Log"]
    XCTAssertTrue(app.staticTexts["No Fuel Stops"].waitForExistence(timeout: 5))
    XCTAssertFalse(log.buttons["Home Currency"].exists)
    let add = log.buttons["AddFuelStopFromLog"]
    let select = log.buttons["Select Fuel Stops"]
    XCTAssertTrue(add.waitForExistence(timeout: 5))
    XCTAssertTrue(select.waitForExistence(timeout: 5))
    XCTAssertLessThan(add.frame.midX, select.frame.midX)
    addFuelStop(using: add)
    XCTAssertTrue(app.buttons["Fuel log row"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(log.buttons["Done"].waitForExistence(timeout: 5))
    XCTAssertTrue(select.waitForExistence(timeout: 5))
    XCTAssertTrue(select.isEnabled, "Saving the fuel stop should enable selection in the log.")
    select.tap()
    XCTAssertTrue(log.buttons["Select All"].waitForExistence(timeout: 5))
    log.buttons["Select All"].tap()
    XCTAssertFalse(log.buttons["Done"].exists)

    log.buttons["Cancel"].tap()
    XCTAssertTrue(log.buttons["Done"].waitForExistence(timeout: 5))
    XCTAssertFalse(log.buttons["Select All"].exists)
  }

  @MainActor
  func testFuelStopEditRequiresCompleteCoordinatesAndDisplaysSavedLocation() {
    launchHome()
    openFuelLog()
    addFuelStop(using: app.navigationBars["Fuel Log"].buttons["AddFuelStopFromLog"])
    let row = app.buttons["Fuel log row"].firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    row.tap()
    let edit = app.navigationBars["Fuel Stop"].buttons["Edit"]
    XCTAssertTrue(edit.waitForExistence(timeout: 5))
    edit.tap()
    let save = app.navigationBars["Edit Fuel Stop"].buttons["Save"]
    XCTAssertTrue(save.waitForExistence(timeout: 5))

    let latitude = app.textFields["Latitude"]
    if !latitude.isHittable { app.swipeUp() }
    latitude.tap()
    latitude.typeText("53")
    XCTAssertFalse(save.isEnabled)
    let longitude = app.textFields["Longitude"]
    longitude.tap()
    longitude.typeText("6")
    XCTAssertTrue(save.isEnabled)
    let location = app.textFields["Location"]
    location.tap()
    location.typeText("Test Station")
    let country = app.textFields["Country"]
    country.tap()
    country.typeText("Netherlands")
    save.tap()
    XCTAssertTrue(edit.waitForExistence(timeout: 5))
    let heading = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Test Station")).firstMatch
    XCTAssertTrue(heading.waitForExistence(timeout: 5))
  }

  @MainActor
  func testFuelDeletionAndMixedBin() {
    launchHome()
    openFuelLog()
    addFuelStop(using: app.navigationBars["Fuel Log"].buttons["AddFuelStopFromLog"])

    let row = app.buttons["Fuel log row"].firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    row.tap()
    let detail = app.navigationBars["Fuel Stop"]
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    XCTAssertTrue(detail.buttons["Edit"].exists)
    XCTAssertTrue(app.staticTexts["Fuel Quantity"].exists)
    app.buttons["Delete Fuel Stop"].tap()
    let emptyLog = app.staticTexts["No Fuel Stops"]
    XCTAssertTrue(emptyLog.waitForExistence(timeout: 5))
    app.navigationBars["Fuel Log"].buttons["Done"].tap()

    let drive = app.buttons["Drive row 0"]
    drive.swipeLeft(velocity: .slow)
    app.buttons["Delete"].tap()
    XCTAssertTrue(drive.waitForNonExistence(timeout: 5))

    openBin()
    app.buttons["Bin drive row 0"].tap()
    app.buttons["Bin fuel stop row"].tap()
    app.buttons["Restore"].tap()
    let emptyBin = app.staticTexts["The Bin Is Empty"]
    XCTAssertTrue(emptyBin.waitForExistence(timeout: 5))
    app.navigationBars["Bin"].buttons["Done"].tap()
    XCTAssertTrue(drive.waitForExistence(timeout: 5))

    openFuelLog()
    app.buttons["Select Fuel Stops"].tap()
    app.buttons["Select All"].tap()
    app.buttons["Delete"].tap()
    XCTAssertTrue(emptyLog.waitForExistence(timeout: 5))
    app.navigationBars["Fuel Log"].buttons["Done"].tap()

    openBin()
    app.buttons["Bin fuel stop row"].tap()
    app.buttons["Restore"].tap()
    XCTAssertTrue(emptyBin.waitForExistence(timeout: 5))
    app.navigationBars["Bin"].buttons["Done"].tap()

    openFuelLog()
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    row.swipeLeft(velocity: .slow)
    app.buttons["Delete"].tap()
    XCTAssertTrue(emptyLog.waitForExistence(timeout: 5))
    app.navigationBars["Fuel Log"].buttons["Done"].tap()

    drive.swipeLeft(velocity: .slow)
    app.buttons["Delete"].tap()
    XCTAssertTrue(drive.waitForNonExistence(timeout: 5))
    openBin()
    XCTAssertTrue(app.buttons["Bin drive row 0"].exists)
    XCTAssertTrue(app.buttons["Bin fuel stop row"].exists)
    app.buttons["Empty Bin"].tap()
    app.alerts.buttons["Empty Bin"].tap()
    XCTAssertTrue(emptyBin.waitForExistence(timeout: 5))
  }

  private func addFuelStop(using add: XCUIElement) {
    XCTAssertTrue(add.waitForExistence(timeout: 5))
    add.tap()
    let quantity = app.textFields["Fuel Quantity"]
    XCTAssertTrue(quantity.waitForExistence(timeout: 5))
    quantity.tap()
    quantity.typeText("40")
    let price = app.textFields["Price per Unit"]
    price.tap()
    price.typeText("2")
    app.navigationBars["Log Fuel Stop"].buttons["Save"].tap()
  }

  private func openFuelLog() {
    let fuelLog = app.buttons["OpenFuelLog"]
    XCTAssertTrue(fuelLog.waitForExistence(timeout: 5))
    fuelLog.tap()
  }

  private func openBin() {
    app.buttons["More options"].tap()
    app.buttons["Bin"].tap()
  }

  @MainActor
  func testOBDIIAdaptorMenuOpensMatchingScreen() {
    launchHome()

    app.buttons["More options"].tap()
    app.buttons["OBD-II Adaptor"].tap()

    let adaptor = app.navigationBars["OBD-II Adaptor"]
    XCTAssertTrue(adaptor.waitForExistence(timeout: 5))
    XCTAssertFalse(adaptor.buttons["Cancel"].exists)
    adaptor.buttons["Back"].tap()
    XCTAssertTrue(adaptor.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["More options"].isHittable)
  }

  @MainActor
  func testOBDIIAdaptorSheetInExpandedWindow() throws {
    let originalOrientation = XCUIDevice.shared.orientation
    defer { XCUIDevice.shared.orientation = originalOrientation }

    XCUIDevice.shared.orientation = .portrait
    launchHome()
    try requireExpandedWindow()

    app.buttons["More options"].tap()
    app.buttons["OBD-II Adaptor"].tap()

    let adaptor = app.navigationBars["OBD-II Adaptor"]
    XCTAssertTrue(adaptor.waitForExistence(timeout: 5))
    XCTAssertFalse(adaptor.buttons["Back"].exists)
    adaptor.buttons["Close"].tap()
    XCTAssertTrue(adaptor.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["More options"].isHittable)
  }

  @MainActor
  func testOBDIIAdvancedScreenContainsDiagnosticControls() {
    launchHome()

    app.buttons["More options"].tap()
    app.buttons["OBD-II Adaptor"].tap()

    XCTAssertTrue(app.buttons["Scan"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Read Odometer"].exists)
    XCTAssertFalse(app.buttons["Copy Log"].exists)

    app.buttons["Advanced"].tap()

    let advanced = app.navigationBars["Advanced"]
    XCTAssertTrue(advanced.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Read Odometer"].exists)
    XCTAssertTrue(app.buttons["Copy Log"].exists)

    advanced.buttons["Back"].tap()
    let adaptor = app.navigationBars["OBD-II Adaptor"]
    XCTAssertTrue(adaptor.waitForExistence(timeout: 5))
    adaptor.buttons["Back"].tap()
    XCTAssertTrue(adaptor.waitForNonExistence(timeout: 5))
    expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: app.buttons["More options"])
    waitForExpectations(timeout: 5)
  }

  @MainActor
  func testFreshLandscapeLaunchShowsBothSplitViewColumns() throws {
    let originalOrientation = XCUIDevice.shared.orientation
    defer { XCUIDevice.shared.orientation = originalOrientation }

    XCUIDevice.shared.orientation = .landscapeLeft
    app.launch()

    try requireExpandedWindow()

    XCTAssertTrue(app.buttons["NewDriveButton"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Select a Drive"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testDriveEditsCanBeCancelledAndSaved() {
    launchHome()
    app.buttons["Drive row 0"].tap()
    let edit = app.buttons["Edit Drive Details"]
    XCTAssertTrue(edit.waitForExistence(timeout: 5))
    edit.tap()
    let name = app.textFields["Drive name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    let original = name.value as? String
    name.tap()
    name.typeText(" Draft")
    app.buttons["Cancel"].tap()
    XCTAssertTrue(name.waitForNonExistence(timeout: 5))

    edit.tap()
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    XCTAssertEqual(name.value as? String, original)
    name.tap()
    name.typeText(" Revised")
    let revised = (name.value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    XCTAssertNotEqual(revised, original)
    app.buttons["Save"].tap()
    XCTAssertTrue(name.waitForNonExistence(timeout: 5))

    edit.tap()
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    XCTAssertEqual(name.value as? String, revised)
  }

  @MainActor
  func testSelectingDriveShowsDetailAndReturnsToList() throws {
    launchHome()

    app.buttons["Drive row 0"].tap()

    XCTAssertTrue(app.buttons["Edit Drive Details"].waitForExistence(timeout: 5))
    app.buttons["Back"].tap()
    XCTAssertTrue(app.navigationBars["Routes"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testDriveDetailToolbarSurvivesWindowResize() throws {
    let originalOrientation = XCUIDevice.shared.orientation
    defer { XCUIDevice.shared.orientation = originalOrientation }

    XCUIDevice.shared.orientation = .portrait
    launchHome()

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
  func testFullScreenMapHidesCompassAfterRotation() {
    launchHome()
    app.buttons["Drive row 0"].tap()

    let fullScreenMapButton = app.buttons["Full screen map"]
    XCTAssertTrue(fullScreenMapButton.waitForExistence(timeout: 5))
    fullScreenMapButton.tap()

    let backButton = app.buttons["Back"]
    XCTAssertTrue(backButton.waitForExistence(timeout: 5))

    app.rotate(.pi / 4, withVelocity: 1)

    let compass = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS[c] %@", "compass")).firstMatch
    XCTAssertFalse(compass.exists)
    XCTAssertTrue(backButton.isHittable)
  }

  @MainActor
  func testFullScreenMapCoversSplitViewInLandscape() throws {
    let originalOrientation = XCUIDevice.shared.orientation
    defer { XCUIDevice.shared.orientation = originalOrientation }

    XCUIDevice.shared.orientation = .portrait
    launchHome()
    if app.buttons["Show Sidebar"].waitForExistence(timeout: 2) {
      app.buttons["Show Sidebar"].tap()
    }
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
    launchHome()
    if app.buttons["Show Sidebar"].waitForExistence(timeout: 2) {
      app.buttons["Show Sidebar"].tap()
    }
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
    launchHome("-seed-two-drives")

    app.buttons["More options"].tap()
    app.buttons["Select Drives"].tap()
    XCTAssertTrue(app.staticTexts["0 selected"].waitForExistence(timeout: 5), "Selection mode should open.")

    app.buttons["Drive row 0"].tap()
    XCTAssertTrue(app.staticTexts["1 selected"].waitForExistence(timeout: 5), "The first drive should be selected.")
    app.buttons["Drive row 1"].tap()
    XCTAssertTrue(app.staticTexts["2 selected"].waitForExistence(timeout: 5), "Both drives should be selected.")

    app.buttons["Actions"].tap()
    app.buttons["Merge"].tap()

    XCTAssertTrue(app.navigationBars["Merge Drives"].waitForExistence(timeout: 5), "The merge sheet should open.")
    XCTAssertTrue(app.staticTexts["Order"].waitForExistence(timeout: 5), "The sheet should show the drive order.")
    XCTAssertTrue(app.textFields["Drive name"].waitForExistence(timeout: 5), "The sheet should show the name field.")
  }

  @MainActor
  func testDuplicateSelectedDriveReturnsToListWithCopy() {
    launchHome()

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
  func testDeletingFromDetailAndRestoringFromBin() {
    launchHome()

    let row = app.buttons["Drive row 0"]
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    row.tap()
    app.buttons["Delete Drive"].tap()
    XCTAssertTrue(row.waitForNonExistence(timeout: 5))

    let more = app.buttons["More options"]
    XCTAssertTrue(more.waitForExistence(timeout: 5))
    more.tap()
    app.buttons["Bin"].tap()
    let restore = app.buttons["Restore"]
    XCTAssertTrue(restore.waitForExistence(timeout: 5))
    XCTAssertFalse(restore.isEnabled)
    let binRow = app.buttons["Bin drive row 0"]
    binRow.tap()
    XCTAssertTrue(restore.isEnabled)
    XCTAssertGreaterThan(restore.frame.midY, binRow.frame.maxY)
    restore.tap()
    XCTAssertTrue(
      app.staticTexts["The Bin Is Empty"].waitForExistence(timeout: 5),
      "The Bin should be empty after restoring its only drive."
    )

    let done = app.buttons["Done"]
    done.tap()
    XCTAssertTrue(done.waitForNonExistence(timeout: 5), "The Bin sheet should dismiss.")
    XCTAssertTrue(row.waitForExistence(timeout: 5), "The restored drive should reappear in the Home list.")
    XCTAssertFalse(app.buttons["Delete Drive"].exists, "Restoring should leave the drive list open.")
  }

  @MainActor
  func testSwipeAndBulkDeletionCanBeEmptiedFromBin() {
    launchHome("-seed-two-drives")

    let row = app.buttons["Drive row 0"]
    let secondRow = app.buttons["Drive row 1"]
    XCTAssertTrue(secondRow.waitForExistence(timeout: 5))
    secondRow.swipeLeft(velocity: .slow)
    let swipeDelete = app.buttons["Delete"]
    XCTAssertTrue(swipeDelete.waitForExistence(timeout: 5))
    swipeDelete.tap()
    XCTAssertTrue(secondRow.waitForNonExistence(timeout: 5))

    let more = app.buttons["More options"]
    more.tap()
    app.buttons["Select Drives"].tap()
    row.tap()
    app.buttons["Actions"].tap()
    app.buttons["Delete"].tap()
    XCTAssertTrue(row.waitForNonExistence(timeout: 5))

    more.tap()
    app.buttons["Bin"].tap()
    XCTAssertTrue(app.buttons["Bin drive row 1"].waitForExistence(timeout: 5))
    let restore = app.buttons["Restore"]
    XCTAssertFalse(restore.isEnabled)
    app.buttons["Bin drive row 0"].tap()
    app.buttons["Bin drive row 1"].tap()
    XCTAssertTrue(restore.isEnabled)
    restore.tap()
    XCTAssertTrue(app.staticTexts["The Bin Is Empty"].waitForExistence(timeout: 5))
    app.buttons["Done"].tap()
    XCTAssertTrue(app.buttons["Drive row 1"].waitForExistence(timeout: 5))
    row.swipeLeft(velocity: .slow)
    swipeDelete.tap()
    more.tap()
    app.buttons["Bin"].tap()
    XCTAssertTrue(app.buttons["Bin drive row 0"].waitForExistence(timeout: 5))
    app.buttons["Empty Bin"].tap()
    app.alerts.buttons["Empty Bin"].tap()
    XCTAssertTrue(app.staticTexts["The Bin Is Empty"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testSearchNoResults() throws {
    launchHome()
    
    let searchField = activateSearch()
    searchField.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
    searchField.typeText("Nothing will be found")

    XCTAssertTrue(app.staticTexts["No Results for \u{201C}Nothing will be found\u{201D}"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Check the spelling or try a new search."].exists)
    
    XCTAssertTrue(app.buttons["Clear text"].exists)
    XCTAssertTrue(app.buttons["close"].exists)
  }

  @MainActor
  func testActivityFilterStaysAvailableWhenWalksAndSearchAreEmpty() {
    launchHome()
    let picker = app.segmentedControls.firstMatch
    picker.buttons["Walks"].tap()
    XCTAssertTrue(app.staticTexts["No Walks"].waitForExistence(timeout: 5))

    let searchField = activateSearch()
    searchField.tap()
    searchField.typeText("No matching activity")
    XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "No Results")).firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(picker.buttons["Walks"].isSelected)
  }

  @MainActor
  func testDuoActivityFilterKeepsOpenDetail() throws {
    let originalOrientation = XCUIDevice.shared.orientation
    defer { XCUIDevice.shared.orientation = originalOrientation }

    launchHome()
    XCUIDevice.shared.orientation = .landscapeLeft
    try requireExpandedWindow()

    app.buttons["Drive row 0"].tap()
    XCTAssertTrue(app.buttons["Edit Drive Details"].waitForExistence(timeout: 5))
    app.segmentedControls.firstMatch.buttons["Walks"].tap()
    XCTAssertTrue(app.staticTexts["No Walks"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Edit Drive Details"].exists)
  }

  @MainActor
  func testMergeAllowsTwoWalksButDisablesMixedActivitySelection() {
    launchHome("-seed-drive-and-walks")

    app.buttons["More options"].tap()
    app.buttons["Select Drives"].tap()
    app.buttons["Drive row 0"].tap()
    app.buttons["Drive row 2"].tap()
    app.buttons["Actions"].tap()
    XCTAssertFalse(app.buttons["Merge"].isEnabled)
    app.buttons["Drive row 2"].tap()
    if app.buttons["Drive row 2"].isSelected {
      app.buttons["Drive row 2"].tap()
    }
    app.buttons["Drive row 1"].tap()
    app.buttons["Actions"].tap()
    XCTAssertTrue(app.buttons["Merge"].isEnabled)
    app.buttons["Merge"].tap()

    XCTAssertTrue(app.navigationBars["Merge Walks"].waitForExistence(timeout: 5))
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
