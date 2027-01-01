//
//  HomeDistanceState.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import Foundation
import SwiftData

@MainActor
@Observable
final class HomeDistanceState {

  // MARK: - Properties

  private var recovered: [PersistentIdentifier: Double] = [:]

  // MARK: - Actions

  func distance(for route: Route) -> Double? {
    let distance = route.accumulatedDistanceMetres
    guard distance <= 0, route.status == .finished else { return distance }
    return recovered[route.persistentModelID]
  }

  static func missingIDs(in routes: [Route]) -> [PersistentIdentifier] {
    routes.compactMap { route in
      guard route.accumulatedDistanceMetres <= 0, route.status == .finished else { return nil }
      return route.persistentModelID
    }
  }

  func load(_ ids: [PersistentIdentifier], in container: ModelContainer) async {
    let pending = ids.filter { recovered[$0] == nil }
    guard !pending.isEmpty else { return }
    let loader = await HomeDistanceLoader.make(in: container)
    var batch: [PersistentIdentifier: Double] = [:]
    var lastUpdate = ContinuousClock.now
    for id in pending {
      guard !Task.isCancelled else { return }
      if let distance = await loader.distance(for: id) {
        batch[id] = distance
      }
      if lastUpdate.duration(to: .now) >= .milliseconds(200) {
        recovered.merge(batch) { _, new in new }
        batch.removeAll(keepingCapacity: true)
        lastUpdate = .now
      }
    }
    guard !Task.isCancelled, !batch.isEmpty else { return }
    recovered.merge(batch) { _, new in new }
  }
}

@ModelActor
private actor HomeDistanceLoader {
  @concurrent
  static func make(in container: ModelContainer) async -> HomeDistanceLoader {
    HomeDistanceLoader(modelContainer: container)
  }

  func distance(for id: PersistentIdentifier) -> Double? {
    guard let route = self[id, as: Route.self], route.deletedAt == nil else { return nil }
    let positions = (route.positions ?? []).map { ($0.timestamp, $0) }
    return Route.distanceMetres(for: positions.sorted { $0.0 < $1.0 }.map(\.1))
  }
}
