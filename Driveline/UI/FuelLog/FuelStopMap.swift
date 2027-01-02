//
//  FuelStopMap.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import MapKit
import SwiftUI

struct FuelStopMap: View {
  static let pinColor = Color.accentColor

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.displayScale) private var displayScale
  @State private var snapshot: MKMapSnapshotter.Snapshot?
  let coordinate: CLLocationCoordinate2D

  var body: some View {
    GeometryReader { geometry in
      let request = FuelStopMapRequest(
        latitude: coordinate.latitude,
        longitude: coordinate.longitude,
        size: geometry.size,
        scale: displayScale,
        isDark: colorScheme == .dark
      )
      ZStack {
        Color(uiColor: .secondarySystemGroupedBackground)
        if let snapshot {
          Image(uiImage: snapshot.image)
            .resizable()
        }
        Image(systemName: "fuelpump.fill")
          .font(.subheadline)
          .foregroundStyle(.white)
          .padding(8)
          .background(Self.pinColor, in: .circle)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Fuel Stop")
      .allowsHitTesting(false)
      .task(id: request) {
        guard request.size.width > 0, request.size.height > 0 else { return }
        let snapshotter = MKMapSnapshotter(options: request.options)
        let result = try? await snapshotter.start()
        guard !Task.isCancelled else { return }
        snapshot = result
      }
    }
    .frame(height: 230)
  }
}

struct FuelStopMapRequest: Equatable {
  let latitude: CLLocationDegrees
  let longitude: CLLocationDegrees
  let size: CGSize
  let scale: CGFloat
  let isDark: Bool

  var options: MKMapSnapshotter.Options {
    let options = MKMapSnapshotter.Options()
    options.region = MKCoordinateRegion(
      center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
      latitudinalMeters: 800,
      longitudinalMeters: 800
    )
    options.size = size
    options.traitCollection = UITraitCollection { traits in
      traits.displayScale = scale
      traits.userInterfaceStyle = isDark ? .dark : .light
    }
    options.preferredConfiguration = MKStandardMapConfiguration(emphasisStyle: .muted)
    return options
  }
}
