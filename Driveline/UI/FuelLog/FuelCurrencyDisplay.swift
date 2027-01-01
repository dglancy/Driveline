//
//  FuelCurrencyDisplay.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import Foundation

struct FuelCurrencyDisplay {
  let code: String
  let name: String

  private static let supportedCodes: [String] = {
    guard let url = Bundle.main.url(forResource: "Settings", withExtension: "bundle"),
          let data = try? Data(contentsOf: url.appending(path: "Root.plist")),
          let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
          let specifiers = root["PreferenceSpecifiers"] as? [[String: Any]],
          let codes = specifiers.first(where: { $0["Key"] as? String == UserPreferences.homeCurrencyKey })?["Values"] as? [String],
          !codes.isEmpty else { return [UserPreferences.defaultHomeCurrency] }
    return codes
  }()

  static func options(locale: Locale, search: String) -> [Self] {
    supportedCodes.map { code in
      Self(code: code, name: locale.localizedString(forCurrencyCode: code) ?? code)
    }
    .filter { search.isEmpty || $0.code.localizedCaseInsensitiveContains(search) || $0.name.localizedStandardContains(search) }
  }
}
