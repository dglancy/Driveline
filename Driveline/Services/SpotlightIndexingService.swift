//
//  SpotlightIndexingService.swift
//  Driveline
//
//  Created by Damien Glancy on 07/06/2026.
//

import CoreSpotlight
import Foundation
import Observation

// MARK: - Protocol

@MainActor
protocol SpotlightIndexProtocol: AnyObject {

  // MARK: - Actions

  func indexSearchableItems(_ items: [CSSearchableItem]) async throws
  func deleteSearchableItems(withIdentifiers identifiers: [String]) async throws
}

extension CSSearchableIndex: SpotlightIndexProtocol {}

// MARK: - SpotlightIndexingService

@MainActor
@Observable
final class SpotlightIndexingService {

  // MARK: - Properties

  nonisolated static let domainIdentifier = Constants.App.bundleIdentifier

  @ObservationIgnored private let index: any SpotlightIndexProtocol

  // MARK: - Lifecycle

  init(index: any SpotlightIndexProtocol = CSSearchableIndex.default()) {
    self.index = index
  }

  // MARK: - Actions

  func indexDrive(_ route: Route) async {
    guard route.deletedAt == nil else { return }
    await indexItems([Self.searchableItem(for: route)])
  }

  func indexItems(_ items: [CSSearchableItem]) async {
    try? await index.indexSearchableItems(items)
  }

  func deindexDrives(_ ids: [UUID]) async {
    guard !ids.isEmpty else { return }
    try? await index.deleteSearchableItems(withIdentifiers: ids.map(\.uuidString))
  }

  // MARK: - Internal

  nonisolated static func searchableItem(for route: Route) -> CSSearchableItem {
    let attributeSet = CSSearchableItemAttributeSet(contentType: .item)
    attributeSet.title = route.displayName
    let keywords = [route.startPlaceName, route.endPlaceName].compactMap { $0 }
    attributeSet.keywords = keywords.isEmpty ? nil : keywords
    attributeSet.contentDescription = contentDescription(for: route)
    attributeSet.startDate = route.startedAt
    attributeSet.endDate = route.endedAt
    return CSSearchableItem(
      uniqueIdentifier: route.id.uuidString,
      domainIdentifier: Self.domainIdentifier,
      attributeSet: attributeSet
    )
  }

  // MARK: - Private

  nonisolated private static func contentDescription(for route: Route) -> String? {
    switch (route.startPlaceName, route.endPlaceName) {
    case (let start?, let end?): return "\(start) → \(end)"
    case (let start?, nil): return start
    case (nil, let end?): return end
    case (nil, nil): return nil
    }
  }
}
