//
//  RouteDetailMapView.swift
//  Driveline
//
//  Created by Damien Glancy on 31/05/2026.
//

import CoreLocation
import MapKit
import SwiftUI

struct RouteDetailMapView: View {

  // MARK: - Properties

  let segments: [[CLLocationCoordinate2D]]
  @Binding var cameraPosition: MapCameraPosition
  let accessibilityLabel: String

  // MARK: - Body

  var body: some View {
    Map(position: $cameraPosition, interactionModes: []) {
      RouteMapContent(segments: segments)
    }
    .mapStyle(.standard(emphasis: .muted))
    .accessibilityElement()
    .accessibilityLabel(Text(accessibilityLabel))
  }
}
