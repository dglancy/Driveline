//
//  RouteSectionBuilder.swift
//  Driveline
//
//  Created by Damien Glancy on 16/06/2026.
//

import Foundation

@MainActor
enum RouteSectionBuilder {

  // MARK: - Public

  static func sections(
    from routes: [Route],
    searchText: String,
    now: Date = .now,
    calendar: Calendar = .current
  ) -> [RouteSection] {
    let filtered = filter(routes, by: searchText)
    return buildSections(from: filtered, now: now, calendar: calendar)
  }

  // MARK: - Private

  private static func filter(_ routes: [Route], by query: String) -> [Route] {
    guard !query.isEmpty else { return routes }
    return routes.filter { matches($0, query) }
  }

  private static func matches(_ route: Route, _ query: String) -> Bool {
    route.displayName.localizedCaseInsensitiveContains(query) ||
      route.startPlaceName?.localizedCaseInsensitiveContains(query) == true ||
      route.endPlaceName?.localizedCaseInsensitiveContains(query) == true
  }

  private static func buildSections(from routes: [Route], now: Date, calendar: Calendar) -> [RouteSection] {
    let today = calendar.startOfDay(for: now)
    var groupMap: [String: [RouteRow]] = [:]
    var orderedKeys: [String] = []

    for drive in routes.sorted(by: { $0.startedAt > $1.startedAt }) {
      let key = sectionTitle(for: drive.startedAt, today: today, calendar: calendar)
      let row = RouteRow(route: drive)
      if groupMap[key] == nil { orderedKeys.append(key) }
      groupMap[key, default: []].append(row)
    }

    return orderedKeys.map { RouteSection(title: $0, rows: groupMap[$0] ?? []) }
  }

  static func sectionTitle(for date: Date, today: Date, calendar: Calendar) -> String {
    let driveDay = calendar.startOfDay(for: date)
    let daysDiff = calendar.dateComponents([.day], from: driveDay, to: today).day ?? 0
    switch daysDiff {
    case 0: return String(localized: "Today")
    case 1: return String(localized: "Yesterday")
    case 2...6: return date.weekdayName()
    default: return date.monthAndYear()
    }
  }
}
