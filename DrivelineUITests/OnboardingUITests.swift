//
//  OnboardingUITests.swift
//  DrivelineUITests
//
//  Created by Damien Glancy on 17/06/2026.
//

import XCTest

@MainActor
final class OnboardingUITests: BaseXCTestCase {

  // MARK: - Lifecycle

  override func setUp() async throws {
    enableOnboarding()
    try await super.setUp()
  }

  // MARK: - Tests

  func testOnboardingWelcomeScreenIsPresented() {
    XCTAssertTrue(app.staticTexts["Welcome to Driveline"].waitForExistence(timeout: 3))
  }

  func testWelcomeGetStartedDismissesOnboarding() {
    XCTAssertTrue(app.buttons["Get Started"].waitForExistence(timeout: 3))
    app.buttons["Get Started"].tap()
    XCTAssertTrue(app.staticTexts["Welcome to Driveline"].waitForNonExistence(timeout: 3))
  }

  func testAutomationSetupOpensAfterFirstDrive() {
    app.buttons["Get Started"].tap()
    navigateToHomeScreen()
    let setup = app.buttons["Set Up Automated Recording"]
    XCTAssertTrue(setup.waitForExistence(timeout: 3))
    setup.tap()
    XCTAssertTrue(app.staticTexts["Two quick automations"].waitForExistence(timeout: 3))
    app.buttons["Set Up Automations"].tap()
    XCTAssertTrue(app.staticTexts["Set up “Start Route”"].waitForExistence(timeout: 3))
  }
}
