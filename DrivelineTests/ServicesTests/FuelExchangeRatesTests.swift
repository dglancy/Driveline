//
//  FuelExchangeRatesTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Foundation
import Testing
@testable import Driveline

struct FuelExchangeRatesTests {
  @Test(arguments: [("SE", "SEK"), ("NO", "NOK"), ("GB", "GBP"), ("CH", "CHF"), ("IE", "EUR")])
  func mapsFuelStopRegionToCurrency(region: String, code: String) {
    #expect(GeocodingService.currencyCode(for: Locale.Region(region)) == code)
  }

  @Test func sameCurrencyUsesIdentityRate() async throws {
    let rate = try #require(await FuelExchangeRates.shared.lookup(base: "EUR", quote: "EUR", day: "2026-12-30"))
    #expect(rate.rate == 1)
    #expect(rate.date == "2026-12-30")
    #expect(rate.source == .identity)
  }

  @Test func separatesHistoricalAndLatestRatesOnDisk() async throws {
    let suite = "FuelExchangeRatesTests.\(UUID())"
    defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
    let service = FuelExchangeRates(suiteName: suite) { url in
      let row = #"{"base":"SEK","quote":"EUR","date":"2026-12-29","rate":0.0885234123}"#
      let body = url.path() == "/v2/rates" ? "[\(row)]" : row
      let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
      return (Data(body.utf8), response)
    }
    let historical = await service.lookup(base: "SEK", quote: "EUR", day: "2026-12-30")
    #expect(historical?.date == "2026-12-29")
    #expect(historical?.rate == Decimal(885_234_123) / 10_000_000_000)
    let offline = FuelExchangeRates(suiteName: suite) { _ in throw URLError(.notConnectedToInternet) }
    #expect(await offline.lookup(base: "SEK", quote: "EUR", day: "2026-12-30")?.rate == historical?.rate)
    #expect(await offline.lookup(base: "SEK", quote: "EUR", day: nil) == nil)
    _ = await service.lookup(base: "SEK", quote: "EUR", day: nil)
    #expect(await offline.lookup(base: "SEK", quote: "EUR", day: nil)?.rate == historical?.rate)
  }

  @Test func batchCacheConvertsInLocalToHomeDirection() async throws {
    let suite = "FuelExchangeRatesTests.\(UUID())"
    defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
    let service = FuelExchangeRates(suiteName: suite) { url in
      #expect(url.path() == "/v2/rates")
      let body = """
      [{"base":"EUR","quote":"SEK","date":"2026-12-29","rate":10},
      {"base":"EUR","quote":"CHF","date":"2026-12-29","rate":0.8}]
      """
      let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
      return (Data(body.utf8), response)
    }
    await service.prefetch(home: "EUR", localCurrencies: ["SEK", "CHF", "EUR"])
    let offline = FuelExchangeRates(suiteName: suite) { _ in throw URLError(.notConnectedToInternet) }
    #expect(await offline.lookup(base: "SEK", quote: "EUR", day: nil)?.rate == Decimal(1) / 10)
    #expect(await offline.lookup(base: "CHF", quote: "EUR", day: nil)?.rate == Decimal(5) / 4)
  }

  @MainActor
  @Test func manualRateTakesPrecedenceAndCanBeCleared() {
    let request = FuelRateRequest(base: "SEK", quote: "EUR", date: .now)
    let automatic = FuelRate(base: "SEK", quote: "EUR", rate: Decimal(1) / 10, date: request.day, source: .frankfurter)
    #expect(request.resolve(manual: 1, usesManualRate: true, automatic: automatic)?.source == .manual)
    #expect(request.resolve(manual: nil, usesManualRate: false, automatic: automatic)?.source == .frankfurter)
    #expect(request.resolve(manual: 0, usesManualRate: true, automatic: automatic) == nil)
  }

  @MainActor
  @Test func findsCurrencyByCodeAndLocalizedName() {
    let locale = Locale(identifier: "en_IE")
    #expect(FuelCurrencyDisplay.options(locale: locale, search: "sek").map(\.code) == ["SEK"])
    #expect(FuelCurrencyDisplay.options(locale: locale, search: "Swedish krona").map(\.code) == ["SEK"])
  }

  @MainActor
  @Test func calculatesTotalFromLocalizedDecimalInputs() {
    var fields = FuelPhotoFields()
    fields.quantity = "46,25"
    fields.price = "16,99"
    let presenter = FuelStopPresenter(locale: Locale(identifier: "de_DE"), currencyCode: "SEK")
    #expect(fields.localTotal(using: presenter) == Decimal(7_857_875) / 10_000)
  }
}
