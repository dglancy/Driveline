//
//  WeatherAttributionFooter.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI

struct WeatherAttributionFooter: View {

  // MARK: - Properties

  @Environment(\.colorScheme) private var colorScheme
  let legalURL: URL
  let lightMarkURL: URL
  let darkMarkURL: URL

  // MARK: - Body

  var body: some View {
    VStack(spacing: 4) {
      Link(destination: legalURL) {
        AsyncImage(url: colorScheme == .dark ? darkMarkURL : lightMarkURL) { image in
          image.resizable().scaledToFit()
        } placeholder: {
          EmptyView()
        }
        .frame(height: 14)
      }
      Link(String(localized: "Weather data provided by Apple Weather", comment: "Weather attribution footer link"), destination: legalURL)
        .font(.caption2)
        .foregroundStyle(Color(.secondaryLabel))
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 8)
  }
}
