//
//  UITestRouteSeedTests.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

@testable import Driveline
import Foundation
import SwiftData
import Testing

@MainActor
final class UITestRouteSeedTests: SwiftDataBaseTestCase {

  @Test(arguments: [
    ("-ui-testing", [Bool]()),
    ("-seed-drive", [false]),
    ("-seed-two-drives", [false, false]),
    ("-seed-drive-and-walks", [true, true, false])
  ])
  func seedsFinishedRoutesInListOrder(argument: String, expectedWalks: [Bool]) throws {
    AppBootstrap.seedUITestRoutes(in: context!, arguments: [argument])

    let descriptor = FetchDescriptor<Drive>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
    let routes = try ModelContext(container!).fetch(descriptor)
    #expect(routes.map(\.isWalk) == expectedWalks)
    #expect(Set(routes.map { Calendar.current.startOfDay(for: $0.startedAt) }).count <= 1)
    for route in routes {
      #expect(route.status == .finished)
      #expect(try #require(route.endedAt) > route.startedAt)
      #expect(route.positions?.count == 2)
    }
  }
}
