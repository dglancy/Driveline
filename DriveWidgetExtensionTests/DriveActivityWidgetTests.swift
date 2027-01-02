//
//  DriveActivityWidgetTests.swift
//  DriveWidgetExtensionTests
//
//  Created by Damien Glancy on 14/06/2026.
//

import Foundation
import SwiftUI
import Testing

@Suite
@MainActor
struct DriveActivityWidgetTests {

  @Test(arguments: [true, false, nil] as [Bool?])
  func activityLayoutsFitTheirPresentation(isWalk: Bool?) throws {
    let attributes = DriveActivityAttributes(startedAt: .now.addingTimeInterval(-120), isWalk: isWalk)
    let state = DriveActivityAttributes.ContentState(
      startPlaceName: nil, distanceMetres: 1_500, avgSpeedMetresPerSecond: 12.5
    )
    let banner = DriveActivityLockScreenView(attributes: attributes, state: state)
    let bottom = DriveActivityExpandedBottomView(attributes: attributes)
    let bannerSize = try renderedSize(banner, width: 360)
    let bottomSize = try renderedSize(bottom, width: 320)
    #expect(bannerSize.height > bottomSize.height)
    #expect(bannerSize.height <= 200)
    #expect(bottomSize.height > 0)
  }

  @Test func compactDistanceUsesLessSpaceThanExpandedStats() throws {
    let compact = try renderedSize(DriveActivityCompactTrailingView(distanceMetres: 500))
    let leading = try renderedSize(DriveActivityExpandedLeadingView(distanceMetres: 500))
    let trailing = try renderedSize(DriveActivityExpandedTrailingView(avgSpeedMetresPerSecond: 10))
    #expect(compact.height > 0)
    #expect(compact.height < leading.height)
    #expect(compact.height < trailing.height)
  }

  private func renderedSize(_ view: some View, width: CGFloat? = nil) throws -> CGSize {
    let renderer = ImageRenderer(content: view.dynamicTypeSize(.large).frame(width: width))
    return try #require(renderer.uiImage).size
  }

  // MARK: - Formatting Helpers

  @Test("formattedDistance returns a non-empty string")
  func testFormattedDistanceNotEmpty() {
    #expect(!formattedDistance(1_000).isEmpty)
  }

  @Test("distanceUnitSymbol returns km or mi")
  func testDistanceUnitSymbol() {
    #expect(["km", "mi"].contains(distanceUnitSymbol()))
  }

  @Test("formattedSpeed returns a non-empty string")
  func testFormattedSpeedNotEmpty() {
    #expect(!formattedSpeed(10).isEmpty)
  }

  @Test("speedUnitSymbol returns km/h or mph")
  func testSpeedUnitSymbol() {
    #expect(["km/h", "mph"].contains(speedUnitSymbol()))
  }

  // MARK: - LiveActivityStatColumn

  @Test("LiveActivityStatColumn stores and renders its values")
  func testLiveActivityStatColumn() {
    let view = LiveActivityStatColumn(value: "12.3", label: "km", sublabel: "Distance")
    #expect(view.value == "12.3")
    #expect(view.label == "km")
    #expect(view.sublabel == "Distance")
    _ = view.body
  }

  // MARK: - LiveActivityTimerColumn

  @Test("LiveActivityTimerColumn stores and renders its start date")
  func testLiveActivityTimerColumn() {
    let startedAt = Date()
    let view = LiveActivityTimerColumn(startedAt: startedAt)
    #expect(view.startedAt == startedAt)
    _ = view.body
  }
}
