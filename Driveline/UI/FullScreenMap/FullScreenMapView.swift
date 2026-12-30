//
//  FullScreenMapView.swift
//  Driveline
//
//  Created by Damien Glancy on 31/05/2026.
//

import MapKit
import SwiftData
import SwiftUI

struct FullScreenMapView: View {

  // MARK: - Properties

  @State private var mapState: FullScreenMapState

  private let onDismiss: (() -> Void)?

  @Environment(\.dismiss) private var dismiss

  // MARK: - Lifecycle

  init(route: Route, modelContainer: ModelContainer, onDismiss: (() -> Void)? = nil) {
    _mapState = State(initialValue: FullScreenMapState(route: route, modelContainer: modelContainer))
    self.onDismiss = onDismiss
  }

  // MARK: - Body

  var body: some View {
    Map(position: $mapState.cameraPosition) {
      RouteMapContent(segments: mapState.coordinateSegments)
    }
    .mapStyle(.standard(emphasis: .muted))
    .mapControlVisibility(.hidden)
    .ignoresSafeArea()
    .accessibilityLabel(Text(RouteDetailPresenter(route: mapState.drive).routeAccessibilityLabel))
    .task { await mapState.loadRoute() }
    .navigationBarBackButtonHidden()
    .toolbar {
      ToolbarItem(placement: .navigation) {
        Button {
          if let onDismiss {
            onDismiss()
          } else {
            dismiss()
          }
        } label: {
          Label(
            String(localized: "Back", comment: "Full screen map toolbar action"),
            systemImage: Icons.Navigation.chevronLeft
          )
        }
      }
    }
  }

}

// MARK: - Preview

#Preview {
  let container = PreviewSampleData.previewContainer()
  let drive = PreviewSampleData.sampleDrive(in: container.mainContext)
  return NavigationStack {
    FullScreenMapView(route: drive, modelContainer: container)
  }
  .modelContainer(container)
}
