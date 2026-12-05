//
//  DriveDetailToolbarLayoutTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 05/12/2026.
//

@testable import Driveline
import SwiftUI
import Testing

@Suite("DriveDetailToolbarLayout")
@MainActor
struct DriveDetailToolbarLayoutTests {

  @Test
  func regularWidthUsesOverflowMenu() {
    #expect(DriveDetailToolbarLayout.usesOverflowMenu(horizontalSizeClass: .regular))
  }

  @Test(arguments: [UserInterfaceSizeClass.compact, nil])
  func nonRegularWidthUsesBottomBar(horizontalSizeClass: UserInterfaceSizeClass?) {
    #expect(!DriveDetailToolbarLayout.usesOverflowMenu(horizontalSizeClass: horizontalSizeClass))
  }
}
