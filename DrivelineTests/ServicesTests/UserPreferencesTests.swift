//
//  UserPreferencesTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 17/06/2026.
//

@testable import Driveline
import Testing
import Foundation

@Suite("UserPreferences")
@MainActor
struct UserPreferencesTests {

  // MARK: - Helpers

  private func makePreferences() -> UserPreferences {
    let suiteName = "com.targatrips.Driveline.test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    return UserPreferences(defaults: defaults)
  }

  @Test func savesAndRemovesOdometerAdapter() throws {
    let suiteName = "com.targatrips.Driveline.test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let adapter = AdapterState.Device(id: UUID(), name: "vLinker MC-IOS")
    let preferences = UserPreferences(defaults: defaults)

    preferences.setOdometerAdapter(adapter)
    let restored = try #require(UserPreferences(defaults: defaults).odometerAdapter)
    #expect(restored.id == adapter.id)
    #expect(restored.name == adapter.name)

    preferences.setOdometerAdapter(nil)
    #expect(UserPreferences(defaults: defaults).odometerAdapter == nil)
  }

  @Test func binRetentionDefaultsToThirtyDays() {
    #expect(makePreferences().binRetention == .thirtyDays)
  }

  @Test func homeCurrencyReadsSettingsBundlePreference() throws {
    let url = try #require(Bundle.main.url(forResource: "Settings", withExtension: "bundle"))
      .appending(path: "Root.plist")
    let data = try Data(contentsOf: url)
    let root = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    let specifiers = try #require(root["PreferenceSpecifiers"] as? [[String: Any]])
    let setting = try #require(specifiers.first { $0["Key"] as? String == UserPreferences.homeCurrencyKey })
    let values = try #require(setting["Values"] as? [String])
    #expect(setting["Type"] as? String == "PSMultiValueSpecifier")
    let titles = try #require(setting["Titles"] as? [String])
    #expect(values.count == 30)
    #expect(values == values.sorted())
    let locale = Locale(identifier: "en")
    #expect(FuelCurrencyDisplay.options(locale: locale, search: "").map(\.code) == values)
    #expect(FuelCurrencyDisplay.options(locale: locale, search: "MYR").isEmpty)
    #expect(titles.count == values.count)
    for (title, code) in zip(titles, values) {
      #expect(title.hasPrefix("\(code) – "))
      #expect(title.count > "\(code) – ".count)
    }
    #expect(titles.contains("EUR – Euro"))
    #expect(titles.contains("GBP – Great British Pound"))
    #expect(setting["DefaultValue"] as? String == UserPreferences.defaultHomeCurrency)
    #expect(Set(["EUR", "GBP", "USD", "JPY", "PLN"]).isSubset(of: values))
    #expect(Set(values).count == values.count)

    let suiteName = "com.targatrips.Driveline.test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let preferences = UserPreferences(defaults: defaults)
    #expect(preferences.homeCurrency == UserPreferences.defaultHomeCurrency)
    let key = try #require(setting["Key"] as? String)
    defaults.set("GBP", forKey: key)
    #expect(preferences.homeCurrency == "GBP")
    defaults.set("MYR", forKey: key)
    #expect(preferences.homeCurrency == "MYR")
  }

  @Test(arguments: [
    ("1", UserPreferences.BinRetention.oneDay),
    ("7", .sevenDays),
    ("30", .thirtyDays),
    ("never", .never),
    ("invalid", .thirtyDays)
  ])
  func binRetentionReadsSettings(value: String, expected: UserPreferences.BinRetention) {
    let suiteName = "com.targatrips.Driveline.test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }
    defaults.set(value, forKey: "BinRetentionDays")
    #expect(UserPreferences(defaults: defaults).binRetention == expected)
  }

  @Test func octaneMethodsDefaultToBothAndPreserveGradeOrder() {
    #expect(makePreferences().octaneRatingMethods == .both)
    #expect(OctaneRatingMethods.both.grades == FuelOctane.allCases)
    #expect(OctaneRatingMethods.ron.grades == [.ron95, .ron97, .ron98, .ron99, .ron100, .ron102])
    #expect(OctaneRatingMethods.aki.grades == [.aki85, .aki87, .aki88, .aki89, .aki90, .aki91, .aki92, .aki93, .aki94])
  }

  @Test func changingOctaneMethodsPreservesConfiguredDefault() throws {
    let suiteName = "com.targatrips.Driveline.test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let preferences = UserPreferences(defaults: defaults)
    let key = "PreferredOctaneRatingMethods"

    defaults.set("aki", forKey: key)
    #expect(preferences.defaultFuelOctane == .aki87)
    defaults.set("98", forKey: "DefaultFuelOctane")
    #expect(preferences.defaultFuelOctane == .aki87)
    defaults.set("ron", forKey: key)
    #expect(preferences.defaultFuelOctane == .ron98)
    defaults.set("93", forKey: "DefaultFuelOctane")
    #expect(preferences.defaultFuelOctane == .ron95)
    defaults.set("both", forKey: key)
    #expect(preferences.defaultFuelOctane == .aki93)
    defaults.set("invalid", forKey: key)
    #expect(preferences.octaneRatingMethods == .both)
  }

  @Test func defaultFuelOctaneFallsBackTo95() {
    #expect(makePreferences().defaultFuelOctane == .ron95)
  }

  @Test(arguments: FuelOctane.allCases.map(\.rawValue) + ["invalid"])
  func defaultFuelOctaneReadsSettings(value: String) throws {
    let suiteName = "com.targatrips.Driveline.test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }
    defaults.set(value, forKey: "DefaultFuelOctane")

    #expect(UserPreferences(defaults: defaults).defaultFuelOctane == (FuelOctane(rawValue: value) ?? .ron95))
  }

  @Test func defaultFuelKindFallsBackToE10Petrol() {
    #expect(makePreferences().defaultFuelKind == .e10Petrol)
  }

  @Test(arguments: [
    ("e10Petrol", FuelKind.e10Petrol),
    ("e5Petrol", .e5Petrol),
    ("e0Petrol", .e0Petrol),
    ("diesel", .diesel),
    ("biodiesel", .biodiesel),
    ("electricity", .electricity),
    ("invalid", .e10Petrol)
  ])
  func defaultFuelKindReadsSettings(value: String, expected: FuelKind) throws {
    let suiteName = "com.targatrips.Driveline.test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }
    defaults.set(value, forKey: "DefaultFuelKind")
    #expect(UserPreferences(defaults: defaults).defaultFuelKind == expected)
  }

  // MARK: - Migration

  @Test func removesLegacyActivityTypeWithoutChangingOtherPreferences() throws {
    let suiteName = "com.targatrips.Driveline.test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }
    defaults.set("fitness", forKey: "ActivityType")
    defaults.set("7", forKey: "BinRetentionDays")
    let preferences = UserPreferences(defaults: defaults)

    preferences.removeLegacyActivityType()
    #expect(defaults.object(forKey: "ActivityType") == nil)
    #expect(preferences.binRetention == .sevenDays)

    preferences.removeLegacyActivityType()
    #expect(defaults.object(forKey: "ActivityType") == nil)
    #expect(preferences.binRetention == .sevenDays)
  }

  // MARK: - Onboarding

  @Test func hasCompletedOnboardingDefaultsToFalse() {
    let prefs = makePreferences()
    #expect(prefs.hasCompletedOnboarding == false)
  }

  // MARK: - Automatic Merging

  @Test func automaticallyMergeSameDayDrivesDefaultsToFalse() {
    let prefs = makePreferences()
    #expect(prefs.automaticallyMergeSameDayDrives == false)
  }

  @Test func automaticallyMergeSameDayDrivesReadsStoredValue() {
    let suiteName = "com.targatrips.Driveline.test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.set(true, forKey: "AutomaticallyMergeSameDayDrives")
    let prefs = UserPreferences(defaults: defaults)
    #expect(prefs.automaticallyMergeSameDayDrives == true)
  }

  @Test func pendingAutomaticMergePersistsAndClears() {
    var prefs = makePreferences()
    let day = Date(timeIntervalSinceReferenceDate: 1000)
    let deadline = Date(timeIntervalSinceReferenceDate: 2800)

    prefs.setPendingAutomaticMerge(day: day, deadline: deadline)

    #expect(prefs.pendingAutomaticMerge == .init(day: day, deadline: deadline))
    prefs.clearPendingAutomaticMerge()
    #expect(prefs.pendingAutomaticMerge == nil)
  }

  // MARK: - Onboarding Persistence

  @Test func setHasCompletedOnboardingPersistsTrue() {
    var prefs = makePreferences()
    prefs.setHasCompletedOnboarding(true)
    #expect(prefs.hasCompletedOnboarding == true)
  }

  @Test func setHasCompletedOnboardingCanBeReset() {
    var prefs = makePreferences()
    prefs.setHasCompletedOnboarding(true)
    prefs.setHasCompletedOnboarding(false)
    #expect(prefs.hasCompletedOnboarding == false)
  }

  // MARK: - Welcome

  @Test func hasSeenWelcomeDefaultsToFalse() {
    let prefs = makePreferences()
    #expect(prefs.hasSeenWelcome == false)
  }

  @Test func setHasSeenWelcomePersistsTrue() {
    var prefs = makePreferences()
    prefs.setHasSeenWelcome(true)
    #expect(prefs.hasSeenWelcome == true)
  }

  @Test func setHasSeenWelcomeCanBeReset() {
    var prefs = makePreferences()
    prefs.setHasSeenWelcome(true)
    prefs.setHasSeenWelcome(false)
    #expect(prefs.hasSeenWelcome == false)
  }

  // MARK: - Automation Setup

  @Test func hasSeenAutomationSetupDefaultsToFalse() {
    let prefs = makePreferences()
    #expect(prefs.hasSeenAutomationSetup == false)
  }

  @Test func setHasSeenAutomationSetupPersistsTrue() {
    var prefs = makePreferences()
    prefs.setHasSeenAutomationSetup(true)
    #expect(prefs.hasSeenAutomationSetup == true)
  }

  @Test func setHasSeenAutomationSetupCanBeReset() {
    var prefs = makePreferences()
    prefs.setHasSeenAutomationSetup(true)
    prefs.setHasSeenAutomationSetup(false)
    #expect(prefs.hasSeenAutomationSetup == false)
  }
}
