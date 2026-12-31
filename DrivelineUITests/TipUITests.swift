//
//  TipUITests.swift
//  DrivelineUITests
//
//  Created by Damien Glancy on 16/06/2026.
//

import XCTest

final class TipUITests: BaseXCTestCase {

  // MARK: - Lifecycle

  override func setUp() async throws {
    enableTips()
    try await super.setUp()
  }

  // MARK: - Tests

  @MainActor
  func testRecordButtonTipHiddenInEmptyState() throws {
    // With no drives recorded the home screen shows the empty state, where the
    // record-button tip must stay hidden (the empty state has its own CTA).
    XCTAssertFalse(app.staticTexts["Record a Drive"].waitForExistence(timeout: 3))
  }

  @MainActor
  func testRecordButtonTipAppearsAfterFirstDrive() throws {
    navigateToHomeScreen()

    XCTAssertTrue(app.staticTexts["Record a Drive"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Tap to start manually tracking a new journey."].exists)
  }

  @MainActor
  func testStatsPanelAppearsAfterFirstDrive() throws {
    let routeCount = app.buttons["HomeStatsRouteCount"]
    XCTAssertFalse(routeCount.exists, "The stats panel should be hidden before the first drive.")

    navigatePastEmptyState()
    XCTAssertTrue(app.staticTexts["RecordingBanner"].waitForExistence(timeout: 5))
    app.buttons["FinishDriveButton"].tap()

    XCTAssertTrue(app.buttons["Drive row 0"].waitForExistence(timeout: 5), "The first drive should appear on Home.")
    XCTAssertTrue(routeCount.waitForExistence(timeout: 5), "The stats panel should appear after the first drive.")
  }

  @MainActor
  func testDriveDetailToolbarActionsAppear() throws {
    navigateToHomeScreen()
    dismissRecordButtonTipIfPresent()

    app.buttons["Drive row 0"].tap()

    XCTAssertTrue(app.buttons["Back"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Edit Drive Details"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Full screen map"].exists)
    XCTAssertTrue(app.buttons["Delete Drive"].exists)
  }

  @MainActor
  func testFullScreenMapBackButtonReturnsToDriveDetail() throws {
    navigateToHomeScreen()
    dismissRecordButtonTipIfPresent()

    app.buttons["Drive row 0"].tap()
    app.buttons["Full screen map"].tap()
    app.buttons["Back"].tap()

    XCTAssertTrue(app.buttons["Edit Drive Details"].waitForExistence(timeout: 5))
  }

  // MARK: - Private

  private func dismissRecordButtonTipIfPresent() {
    if app.staticTexts["Record a Drive"].waitForExistence(timeout: 5) {
      app.buttons["Close"].tap()
    }
  }
}
