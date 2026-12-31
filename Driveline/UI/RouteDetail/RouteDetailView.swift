//
//  RouteDetailView.swift
//  Driveline
//
//  Created by Damien Glancy on 30/05/2026.
//

import CoreLocation
import MapKit
import SwiftData
import SwiftUI
import TipKit

struct RouteDetailView: View {

  // MARK: - Properties

  @State private var routeState: RouteDetailState
  @State private var showingFullScreenMap = false
  @State private var showingEditDrive = false

  private let renameDriveTip = EditDriveTip()
  private let onClose: (() -> Void)?
  private let onFullScreenMapPresentationChanged: ((Bool) -> Void)?

  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @Environment(RouteBinService.self) private var driveBinService
  @Environment(SpotlightIndexingService.self) private var spotlightIndexingService
  @Environment(\.modelContext) private var modelContext

  // MARK: - Lifecycle

  init(
    route: Route,
    modelContainer: ModelContainer,
    onClose: (() -> Void)? = nil,
    onFullScreenMapPresentationChanged: ((Bool) -> Void)? = nil
  ) {
    _routeState = State(initialValue: RouteDetailState(route: route, modelContainer: modelContainer))
    self.onClose = onClose
    self.onFullScreenMapPresentationChanged = onFullScreenMapPresentationChanged
  }

  // MARK: - Body

  var body: some View {
    let presenter = RouteDetailPresenter(route: routeState.drive)
    ZStack(alignment: .top) {
      Color(.systemGroupedBackground)
        .ignoresSafeArea()

      GeometryReader { geometry in
        VStack(spacing: 0) {
          RouteDetailMapView(segments: routeState.coordinateSegments, cameraPosition: $routeState.cameraPosition, accessibilityLabel: presenter.routeAccessibilityLabel)
            .frame(height: min(280, max(140, geometry.size.height * 0.4)))
            .task { await routeState.loadRoute() }

          ScrollView {
            VStack(alignment: .leading, spacing: 14) {
              driveHeader(presenter: presenter)
              statTiles
              endpointsCard(presenter: presenter)
              RouteDetailWeatherCard(presenter: presenter) { routeState.loadWeatherAttribution() }
              if presenter.showsOdometer {
                RouteDetailOdometerCard(start: presenter.startOdometer, end: presenter.endOdometer)
              }
              RouteDetailMetadataCard(presenter: presenter, maxSpeedMPS: routeState.maxSpeedMetresPerSecond, positionCount: routeState.positionCount)
              shareDriveButton
              Spacer()
              weatherAttributionFooter
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
          }
          .padding(.top, 20)
          .contentMargins(.top, 0, for: .scrollContent)
        }
      }

      if let progress = routeState.exportProgress {
        VideoExportProgressPanel(
          progress: progress,
          progressText: RouteDetailPresenter.exportProgress(progress)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
      }
    }
    .navigationBarBackButtonHidden()
    .toolbar {
      RouteDetailActionToolbar(
          renameDriveTip: renameDriveTip,
          onBack: close,
          onEdit: {
            renameDriveTip.invalidate(reason: .actionPerformed)
            showingEditDrive = true
          },
          onDuplicate: duplicateDrive,
          onDelete: deleteDrive,
          onShowFullScreenMap: showFullScreenMap
        )
    }
    .toolbarVisibility(.visible, for: .bottomBar)
    .navigationDestination(isPresented: $showingFullScreenMap) {
      FullScreenMapView(
        route: routeState.drive,
        modelContainer: routeState.drive.modelContext?.container ?? modelContext.container,
        onDismiss: { showingFullScreenMap = false }
      )
    }
    .onChange(of: showingFullScreenMap, initial: false) { _, isPresented in
      onFullScreenMapPresentationChanged?(isPresented)
    }
    .sheet(isPresented: $showingEditDrive) {
      EditRouteView(route: routeState.drive)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
    .sheet(item: $routeState.shareItem) { item in
      ActivityView(activityItems: [item.url])
    }
    .alert(
      String(localized: "Couldn't Share Drive", comment: "Export failure alert title"),
      isPresented: $routeState.showingExportError
    ) {
      Button(String(localized: "OK", comment: "Dismiss export error alert"), role: .cancel) { }
    } message: {
      Text(routeState.exportErrorMessage ?? "")
    }
  }

  private func duplicateDrive() {
    guard let copy = RouteDuplication.duplicate(routeState.drive, in: modelContext) else { return }
    Task { await spotlightIndexingService.indexDrive(copy) }
    close()
  }

  private func deleteDrive() {
    let id = routeState.drive.persistentModelID
    Task {
      if await driveBinService.moveToBin([id]) { close() }
    }
  }

  private func close() {
    if let onClose {
      onClose()
    } else {
      dismiss()
    }
  }

  private func showFullScreenMap() {
    showingFullScreenMap = true
  }

  // MARK: - Private Views

  private func driveHeader(presenter: RouteDetailPresenter) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(presenter.name)
        .font(.title.weight(.bold))
        .foregroundStyle(Color(.label))
        .lineLimit(2)
        .minimumScaleFactor(0.1)
        .dynamicTypeSize(.xSmall ... .accessibility1)
      RouteDetailDate(
        date: presenter.dateString,
        categoryLabel: presenter.categoryDisplayName
      )
    }
  }

  private var statTiles: some View {
    let stats = RouteStatsPresenter(route: routeState.drive)
    return HStack(spacing: 10) {
      RouteStatTile(
        icon: "ruler",
        label: String(localized: "Distance", comment: "Stat tile label"),
        value: stats.distanceValue,
        unit: stats.distanceUnit
      )
      RouteStatTile(
        icon: "clock",
        label: String(localized: "Duration", comment: "Stat tile label"),
        value: stats.durationValue,
        unit: stats.durationUnit
      )
      RouteStatTile(
        icon: "speedometer",
        label: String(localized: "Avg Speed", comment: "Stat tile label"),
        value: stats.avgSpeedValue,
        unit: stats.avgSpeedUnit
      )
    }
  }

  private func endpointsCard(presenter: RouteDetailPresenter) -> some View {
    VStack(spacing: 0) {
      IconRow(
        title: presenter.startPlace ?? String(localized: "Unknown", comment: "Unknown place name"),
        subtitle: String(localized: "Departure", comment: "Endpoint row subtitle"),
        trailing: presenter.departureTime
      ) {
        Circle()
          .fill(Color.green)
          .frame(width: 13, height: 13)
          .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
          .shadow(color: .black.opacity(0.15), radius: 1)
      }

      Divider().padding(.leading, 52)

      IconRow(
        title: presenter.endPlace ?? String(localized: "Unknown", comment: "Unknown place name"),
        subtitle: String(localized: "Arrival", comment: "Endpoint row subtitle"),
        trailing: presenter.arrivalTime
      ) {
        Image(systemName: Icons.Drive.finishFlag)
          .font(.body.weight(.medium))
          .foregroundStyle(.red)
          .dynamicTypeSize(.xSmall ... .xxxLarge)
      }
    }
    .cardBackground(cornerRadius: 16)
  }

  @ViewBuilder
  private var weatherAttributionFooter: some View {
    if let legalURL = routeState.weatherAttributionLegalURL,
       let lightMarkURL = routeState.weatherAttributionLightMarkURL,
       let darkMarkURL = routeState.weatherAttributionDarkMarkURL {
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

  private var shareDriveButton: some View {
    Menu {
      Button {
        Task { await routeState.share(.gpx) }
      } label: {
        Label(String(localized: "Share as GPX", comment: "Share drive as GPX"), systemImage: Icons.Options.gpxFile)
      }
      Button {
        Task { await routeState.share(.png) }
      } label: {
        Label(RouteDetailPresenter.shareImageLabel, systemImage: Icons.Options.pngImage)
      }
      Button {
        Task { await routeState.share(.mp4) }
      } label: {
        Label(RouteDetailPresenter.shareVideoLabel, systemImage: Icons.Options.video)
      }
    } label: {
      Label(String(localized: "Share Drive", comment: "Share button"), systemImage: Icons.Options.sharing)
        .font(.body.weight(.medium))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .overlay(alignment: .trailing) {
          if routeState.isPreparingExport && routeState.exportProgress == nil {
            ProgressView().padding(.trailing, 16)
          }
        }
    }
    .disabled(!routeState.canExport || routeState.isPreparingExport)
    .cardBackground(cornerRadius: 16)
  }
}

// MARK: - VideoExportProgressPanel

private struct VideoExportProgressPanel: View {
  let progress: Double
  let progressText: String

  var body: some View {
    VStack(spacing: 12) {
      Gauge(value: progress) {
        Text("Preparing Video", comment: "Label for video export progress")
      } currentValueLabel: {
        Text(progressText)
          .font(.caption.weight(.semibold))
          .monospacedDigit()
      }
      .gaugeStyle(.accessoryCircularCapacity)
      .tint(.accentColor)
      .frame(width: 72, height: 72)

      Text("Preparing Video", comment: "Title shown while a video export is being prepared")
        .font(.headline)
    }
    .padding(20)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    .shadow(color: .black.opacity(0.15), radius: 16, y: 8)
    .accessibilityElement(children: .combine)
  }
}

// MARK: - RouteDetailActionToolbar

private struct RouteDetailActionToolbar: ToolbarContent {

  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  let renameDriveTip: EditDriveTip
  let onBack: () -> Void
  let onEdit: () -> Void
  let onDuplicate: () -> Void
  let onDelete: () -> Void
  let onShowFullScreenMap: () -> Void

  var body: some ToolbarContent {
    ToolbarItem(placement: .navigation) {
      Button(action: onBack) {
        Label(String(localized: "Back", comment: "Drive detail toolbar action"), systemImage: Icons.Navigation.chevronLeft)
      }
    }

    if RouteDetailToolbarLayout.usesOverflowMenu(horizontalSizeClass: horizontalSizeClass) {
      ToolbarOverflowMenu {
        actionButtons
      }
    } else {
      ToolbarItemGroup(placement: .bottomBar) {
        actionButtons
      }
    }
  }

  @ViewBuilder
  private var actionButtons: some View {
    Button(action: onEdit) {
      Label(String(localized: "Edit Drive Details", comment: "Drive detail toolbar action"), systemImage: "pencil")
    }
    .popoverTip(renameDriveTip)

    Button(action: onShowFullScreenMap) {
      Label(String(localized: "Full screen map", comment: "Drive detail toolbar action"), systemImage: Icons.Options.map)
    }

    Button(action: onDuplicate) {
      Label(String(localized: "Duplicate Drive", comment: "Drive detail toolbar action"), systemImage: "plus.square.on.square")
    }

    Button(role: .destructive, action: onDelete) {
      Label(String(localized: "Delete Drive", comment: "Drive detail toolbar action"), systemImage: "trash")
    }
  }
}

enum RouteDetailToolbarLayout {
  static func usesOverflowMenu(horizontalSizeClass: UserInterfaceSizeClass?) -> Bool {
    horizontalSizeClass == .regular
  }
}

// MARK: - RouteDetailWeatherCard

private struct RouteDetailWeatherCard: View {

  // MARK: - Properties

  let presenter: RouteDetailPresenter
  let onLoadAttribution: () -> Void

  // MARK: - Body

  var body: some View {
    if presenter.hasWeather {
      VStack(spacing: 0) {
        if let symbol = presenter.startWeatherSymbol,
           let description = presenter.startWeatherDescription {
          IconRow(
            title: description,
            subtitle: String(localized: "At Departure", comment: "Weather row subtitle"),
            trailing: presenter.startWeatherTemperature
          ) {
            Image(systemName: symbol)
              .symbolRenderingMode(.multicolor)
              .font(.callout)
              .frame(width: 24)
              .dynamicTypeSize(.xSmall ... .accessibility1)
          }
        }

        if let symbol = presenter.endWeatherSymbol,
           let description = presenter.endWeatherDescription {
          Divider().padding(.leading, 52)
          IconRow(
            title: description,
            subtitle: String(localized: "At Arrival", comment: "Weather row subtitle"),
            trailing: presenter.endWeatherTemperature
          ) {
            Image(systemName: symbol)
              .symbolRenderingMode(.multicolor)
              .font(.callout)
              .frame(width: 24)
              .dynamicTypeSize(.xSmall ... .accessibility1)
          }
        }
      }
      .cardBackground(cornerRadius: 16)
      .task { onLoadAttribution() }
    }
  }
}

// MARK: - RouteDetailOdometerCard

private struct RouteDetailOdometerCard: View {
  let start: String
  let end: String

  var body: some View {
    VStack(spacing: 0) {
      odometerRow(at: String(localized: "At Departure", comment: "Odometer row subtitle"), value: start)
      Divider().padding(.leading, 52)
      odometerRow(at: String(localized: "At Arrival", comment: "Odometer row subtitle"), value: end)
    }
    .cardBackground(cornerRadius: 16)
  }

  private func odometerRow(at endpoint: String, value: String) -> some View {
    IconRow(title: String(localized: "Odometer"), subtitle: endpoint, trailing: value) {
      Image(systemName: Icons.Stats.speed)
        .font(.callout)
        .foregroundStyle(.secondary)
        .dynamicTypeSize(.xSmall ... .accessibility1)
    }
  }
}

// MARK: - RouteDetailMetadataCard

private struct RouteDetailMetadataCard: View {

  // MARK: - Properties

  let presenter: RouteDetailPresenter
  let maxSpeedMPS: CLLocationSpeed
  let positionCount: Int

  // MARK: - Body

  var body: some View {
    VStack(spacing: 0) {
      if presenter.showsTopSpeed {
        IconRow(title: String(localized: "Top Speed", comment: "Metadata row"), trailing: presenter.topSpeed(maxSpeedMPS: maxSpeedMPS)) {
          Image(systemName: Icons.Stats.speed)
            .font(.callout)
            .foregroundStyle(.secondary)
            .dynamicTypeSize(.xSmall ... .accessibility1)
        }

        Divider().padding(.leading, 52)
      }

      IconRow(title: String(localized: "Track Points", comment: "Metadata row"), trailing: presenter.trackPoints(count: positionCount)) {
        Image(systemName: Icons.Stats.location)
          .font(.callout)
          .foregroundStyle(.secondary)
          .dynamicTypeSize(.xSmall ... .accessibility1)
      }

      if let locationSource = presenter.locationSourceDisplayName {
        Divider().padding(.leading, 52)

        IconRow(title: String(localized: "Location Provided By", comment: "Metadata row"), trailing: locationSource) {
          Image(systemName: Icons.Stats.gpsSignal)
            .font(.callout)
            .foregroundStyle(.secondary)
            .dynamicTypeSize(.xSmall ... .accessibility1)
        }
      }

      Divider().padding(.leading, 52)

      IconRow(title: String(localized: "Started by", comment: "Metadata row"), trailing: presenter.triggerDisplayName) {
        Image(systemName: Icons.Stats.startedBy)
          .font(.callout)
          .foregroundStyle(.secondary)
          .dynamicTypeSize(.xSmall ... .accessibility1)
      }
    }
    .cardBackground(cornerRadius: 16)
  }
}

private struct RouteDetailDate: View {
  let date: String
  let categoryLabel: String?

  var body: some View {
    if let categoryLabel {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) {
          dateText
          RouteCategoryBadge(label: categoryLabel)
        }
        VStack(alignment: .leading, spacing: 4) {
          dateText
          RouteCategoryBadge(label: categoryLabel)
        }
      }
    } else {
      dateText
    }
  }

  private var dateText: some View {
    Text(date)
      .font(.callout)
      .foregroundStyle(.secondary)
      .dynamicTypeSize(.xSmall ... .accessibility1)
  }
}

// MARK: - Preview

#Preview {
  let container = PreviewSampleData.previewContainer()
  let drive = PreviewSampleData.sampleDrive(in: container.mainContext)
  return NavigationStack {
    RouteDetailView(route: drive, modelContainer: container)
  }
  .modelContainer(container)
  .environment(SpotlightIndexingService())
  .environment(RouteBinService(modelContainer: container, spotlight: SpotlightIndexingService()))
}
