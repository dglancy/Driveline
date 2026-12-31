//
//  FuelExchangeRates.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation

nonisolated struct FuelRate: Codable, Sendable {
  enum Source: String, Codable, Sendable {
    case identity, frankfurter, manual
  }

  let base: String
  let quote: String
  let rate: Decimal
  let date: String
  let source: Source
}

actor FuelExchangeRates {
  static let shared = FuelExchangeRates()

  private struct Cached: Codable {
    let rate: FuelRate
    let fetchedAt: Date
  }

  private struct Response: Decodable {
    let base: String
    let quote: String
    let date: String
    let rate: Decimal
  }

  private let defaults: UserDefaults
  private let fetch: @Sendable (URL) async throws -> (Data, URLResponse)

  init(
    suiteName: String? = nil,
    fetch: @escaping @Sendable (URL) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(from: $0) }
  ) {
    defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    self.fetch = fetch
  }

  nonisolated static func day(_ date: Date) -> String {
    var style = Date.ISO8601FormatStyle().year().month().day().dateSeparator(.dash)
    style.timeZone = .current
    return style.format(date)
  }

  func lookup(base: String, quote: String, day: String?) async -> FuelRate? {
    if base == quote {
      return FuelRate(base: base, quote: quote, rate: 1, date: day ?? Self.day(.now), source: .identity)
    }

    let cached = cachedRate(base: base, quote: quote, day: day)
    if let cached, day != nil || isFresh(cached) { return cached.rate }

    var endpoint = URLComponents()
    endpoint.scheme = "https"
    endpoint.host = "api.frankfurter.dev"
    if let day {
      endpoint.path = "/v2/rates"
      endpoint.queryItems = [
        .init(name: "base", value: base), .init(name: "quotes", value: quote), .init(name: "date", value: day)
      ]
    } else {
      endpoint.path = "/v2/rate/\(base)/\(quote)"
    }

    guard let url = endpoint.url,
          let (data, reply) = try? await fetch(url),
          (reply as? HTTPURLResponse)?.statusCode == 200 else { return cached?.rate }

    let decoder = JSONDecoder()
    let response: Response?
    if day == nil {
      response = try? decoder.decode(Response.self, from: data)
    } else {
      response = (try? decoder.decode([Response].self, from: data))?.first
    }
    guard let response, response.base == base, response.quote == quote, response.rate > 0 else {
      return cached?.rate
    }

    let rate = FuelRate(base: base, quote: quote, rate: response.rate, date: response.date, source: .frankfurter)
    store(rate, day: day)
    return rate
  }

  func prefetch(home: String, localCurrencies: Set<String>) async {
    let quotes = localCurrencies.filter { code in
      guard code != home else { return false }
      return cachedRate(base: code, quote: home, day: nil).map(isFresh) != true
    }
    guard quotes.count > 1 else { return }
    var endpoint = URLComponents()
    endpoint.scheme = "https"
    endpoint.host = "api.frankfurter.dev"
    endpoint.path = "/v2/rates"
    endpoint.queryItems = [.init(name: "base", value: home), .init(name: "quotes", value: quotes.sorted().joined(separator: ","))]
    guard let url = endpoint.url, let (data, reply) = try? await fetch(url),
          (reply as? HTTPURLResponse)?.statusCode == 200,
          let rows = try? JSONDecoder().decode([Response].self, from: data) else { return }

    for row in rows where row.base == home && quotes.contains(row.quote) && row.rate > 0 {
      guard cachedRate(base: row.quote, quote: home, day: nil).map(isFresh) != true else { continue }
      let rate = FuelRate(base: row.quote, quote: home, rate: 1 / row.rate, date: row.date, source: .frankfurter)
      store(rate, day: nil)
    }
  }

  private func cacheKey(base: String, quote: String, day: String?) -> String {
    "fuelRate.\(base).\(quote).\(day ?? "latest")"
  }

  private func cachedRate(base: String, quote: String, day: String?) -> Cached? {
    defaults.data(forKey: cacheKey(base: base, quote: quote, day: day)).flatMap {
      try? JSONDecoder().decode(Cached.self, from: $0)
    }
  }

  private func isFresh(_ cached: Cached) -> Bool {
    Date.now.timeIntervalSince(cached.fetchedAt) < 86_400
  }

  private func store(_ rate: FuelRate, day: String?) {
    if let data = try? JSONEncoder().encode(Cached(rate: rate, fetchedAt: .now)) {
      defaults.set(data, forKey: cacheKey(base: rate.base, quote: rate.quote, day: day))
    }
  }
}
