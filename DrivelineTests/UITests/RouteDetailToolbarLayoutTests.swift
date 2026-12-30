//
//  RouteDetailToolbarLayoutTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 05/12/2026.
//

@testable import Driveline
import SwiftUI
import Testing

@Suite("RouteDetailToolbarLayout")
@MainActor
struct RouteDetailToolbarLayoutTests {

  @Test
  func regularWidthUsesOverflowMenu() {
    #expect(RouteDetailToolbarLayout.usesOverflowMenu(horizontalSizeClass: .regular))
  }

  @Test(arguments: [UserInterfaceSizeClass.compact, nil])
  func nonRegularWidthUsesBottomBar(horizontalSizeClass: UserInterfaceSizeClass?) {
    #expect(!RouteDetailToolbarLayout.usesOverflowMenu(horizontalSizeClass: horizontalSizeClass))
  }
}
