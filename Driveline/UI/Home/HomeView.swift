//
//  HomeView.swift
//  Driveline
//
//  Created by Damien Glancy on 30/05/2026.
//

import CoreLocation
import CoreSpotlight
import SwiftUI
import SwiftData
import TipKit

struct HomeView: View {

  // MARK: - Properties

  @Environment(AdapterState.self) private var adapterState
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(RouteRecordingService.self) private var driveService
  @Environment(SpotlightIndexingService.self) private var spotlightIndexingService
  @Environment(LocationService.self) private var locationService
  @Environment(\.modelContext) private var modelContext
  @Environment(\.openURL) private var openURL
  let isOnboardingPresented: Bool

  @Environment(RouteBinService.self) private var driveBinService
  @Query(filter: #Predicate<Route> { $0.deletedAt == nil }, sort: \Route.startedAt, order: .reverse)
  private var drives: [Route]

  @State private var selectedDriveID: UUID?
  @State private var columnVisibility: NavigationSplitViewVisibility = .all
  @State private var isFullScreenMapPresented = false
  @State private var isSidebarHidden = false
  @State private var wasSidebarHiddenBeforeFullScreenMap = false
  @State private var preferredCompactColumn: NavigationSplitViewColumn = .sidebar
  @State private var searchText: String = ""
  @State private var activityFilter: HomeActivityFilter = .all
  @State private var pendingWalk = false
  @State private var statsScope: StatsScope = .last30Days
  @State private var distanceState = HomeDistanceState()
  @State private var isSelectMode: Bool = false
  @State private var selectedDriveIDs: Set<UUID> = []
  @State private var mergeSelection: MergeSelection?
  @State private var showingFuelLog = false
  @State private var showingBin = false
  @State private var showingOdometer = false
  @State private var showingOdometerSheet = false
  @State private var isUsingInnerDisplay = false
  @State private var showingLocationPrimer: Bool = false
  @State private var showingAutomationSetup: Bool = false
  @State private var hasSeenAutomationSetup: Bool = UserPreferences().hasSeenAutomationSetup

  // MARK: - Computed Properties

  private var filteredRoutes: [Route] {
    guard activityFilter != .all else { return drives }
    return drives.filter { activityFilter.includes(isWalk: $0.isWalk) }
  }

  private var isSearchActive: Bool { !searchText.isEmpty }
  private var selectedDrives: [Route] {
    let selected = drives.filter { selectedDriveIDs.contains($0.id) && $0.status == .finished }
    return RouteSectionBuilder.filter(selected, by: searchText).filter { activityFilter.includes(isWalk: $0.isWalk) }
  }
  private var selectedDrive: Route? {
    guard let selectedDriveID else { return nil }
    return drives.first { $0.id == selectedDriveID }
  }

  // MARK: - Body

  var body: some View {
    NavigationSplitView(
      columnVisibility: $columnVisibility,
      preferredCompactColumn: $preferredCompactColumn
    ) {
      let routes = filteredRoutes
      let missingIDs = HomeDistanceState.missingIDs(in: routes)
      let sections = RouteSectionBuilder.sections(newestFirst: routes, searchText: searchText)
      VStack(spacing: 0) {
        HomeActivityPicker(selection: $activityFilter)
        content(routes: routes, sections: sections)
      }
        .navigationTitle("Routes")
        .task(id: missingIDs, priority: .utility) {
          await distanceState.load(missingIDs, in: modelContext.container)
        }
        .searchable(text: $searchText, prompt: "Search")
        .searchDictationBehavior(.inline(activation: .onSelect))
        .onChange(of: searchText) { selectedDriveIDs.removeAll() }
        .onChange(of: activityFilter) { selectedDriveIDs.removeAll() }
        .toolbar {
          HomeToolbar(
            isSelectMode: isSelectMode,
            isSectionsEmpty: sections.isEmpty,
            onExitSelectMode: exitSelectMode,
            onEnterSelectMode: enterSelectMode,
            onOpenSettings: openSettings,
            onOpenFuelLog: { showingFuelLog = true },
            onOpenBin: { showingBin = true },
            onOpenOdometer: openOdometer,
            onRecord: attemptManualRecord
          )
        }
        .onChange(of: driveService.isRecording, initial: true, updateRecordingTips)
        .onChange(of: drives.isEmpty, initial: true, updateRecordButtonTip)
        .navigationSplitViewColumnWidth(min: 320, ideal: 380, max: 480)
    } detail: {
      detail
    }
      .navigationSplitViewStyle(.balanced)
      .onChange(of: selectedDrive?.id) { previousID, currentID in
        if currentID != nil {
          showingOdometer = false
        } else if previousID != nil && !showingOdometer {
          closeSelectedDrive()
        }
      }
      .onChange(of: showingOdometer) { _, isShowing in
        if !isShowing { disconnectOdometerSetup() }
      }
      .onChange(of: scenePhase) { _, phase in
        if phase == .background && (showingOdometer || showingOdometerSheet) { disconnectOdometerSetup() }
      }
      .background {
        if #available(iOS 27.1, *) {
          GeometryReader { geometry in
            let hasFold = !geometry.reservedRegions(kind: .division, options: .includeInactive).isEmpty
            Color.clear.onChange(of: hasFold && horizontalSizeClass == .regular, initial: true) { _, isInner in
              isUsingInnerDisplay = isInner
            }
          }
        }
      }
      .onChange(of: columnVisibility, initial: false, updateSidebarVisibilityPreference)
      .onContinueUserActivity(CSSearchableItemActionType, perform: handleSpotlightActivity)
      .modifier(RecordingScreenModifier())
      .modifier(LocationPrimerModifier(
        isPresented: $showingLocationPrimer,
        onStartDrive: { startRecording(isWalk: pendingWalk) }
      ))
      .modifier(AutomationSetupModifier(
        isPresented: $showingAutomationSetup,
        hasSeenAutomationSetup: $hasSeenAutomationSetup
      ))
      .sheet(item: $mergeSelection, content: mergeSheet)
      .sheet(isPresented: $showingFuelLog) {
        NavigationStack {
          FuelLogView()
        }
      }
      .sheet(isPresented: $showingBin) { RouteBinView() }
      .sheet(isPresented: $showingOdometerSheet, onDismiss: disconnectOdometerSetup) {
        NavigationStack {
          OdometerView(isPresentedAsSheet: true) { showingOdometerSheet = false }
        }
      }
  }

  // MARK: - Private Views

  private var detail: some View {
    NavigationStack {
      if showingOdometer {
        OdometerView(isPresentedAsSheet: false, onBack: closeOdometer)
      } else if let selectedDrive {
        RouteDetailView(
          route: selectedDrive,
          modelContainer: modelContext.container,
          onClose: closeSelectedDrive,
          onFullScreenMapPresentationChanged: updateFullScreenMapPresentation
        )
        .id(selectedDrive.id)
      } else {
        HomeDetailPlaceholderView()
      }
    }
  }

  private func mergeSheet(selection: MergeSelection) -> some View {
    MergeRoutesView(
      routes: selection.routes,
      modelContainer: modelContext.container,
      spotlight: spotlightIndexingService,
      onMerged: exitSelectMode
    )
  }

  @ViewBuilder
  private func content(routes: [Route], sections: [RouteSection]) -> some View {
    if sections.isEmpty {
      if isSearchActive {
        ContentUnavailableView.search
      } else {
        emptyState
      }
    } else {
      driveList(routes: routes, sections: sections)
    }
  }

  private var emptyState: some View {
    ContentUnavailableView {
      Label(activityFilter.emptyTitle, systemImage: activityFilter == .walks ? "figure.walk" : Icons.Widgets.car)
    } description: {
      Text(activityFilter.emptyMessage)
    } actions: {
      Group {
        if activityFilter == .all {
          Menu {
            RecordMenuActions(onRecord: attemptManualRecord)
          } label: {
            Text("Record", comment: "Recording action label")
          }
        } else {
          Button {
            attemptManualRecord(isWalk: activityFilter == .walks)
          } label: {
            Text("Record", comment: "Recording action label")
          }
        }
      }
      .buttonStyle(.borderedProminent)
      .accessibilityIdentifier("EmptyStateRecordButton")
    }
  }

  private func driveList(routes: [Route], sections: [RouteSection]) -> some View {
    List(selection: $selectedDriveID) {
      if !isSelectMode && !isSearchActive {
        Section {
          HomeRouteStats(
            routes: routes,
            distanceState: distanceState,
            activityFilter: activityFilter,
            isOnboardingPresented: isOnboardingPresented,
            statsScope: $statsScope
          )
          .listRowInsets(EdgeInsets())
          .listRowBackground(Color.clear)
          .listRowSeparator(.hidden)
          .popoverTip(StatsPanelTip())
        }
        .listSectionSpacing(8)
      }

      if !hasSeenAutomationSetup && !isSelectMode && !isSearchActive
          && (!Driveline.isUITesting() || Driveline.isOnboardingTesting()) {
        Section {
          HomeAutomationSetupPanelView { showingAutomationSetup = true }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .listSectionSpacing(8)
      }

      ForEach(sections) { section in
        routeSection(section)
      }

    }
    .contentMargins(.top, 0, for: .scrollContent)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if isSelectMode {
        let selection = selectedDrives
        let selectionCount = selection.count
        SelectionToolbar(
          selectionCount: selectionCount,
          selectionCountText: HomePresenter.selectionCountText(selectionCount),
          onMerge: triggerMerge,
          hasMixedActivityTypes: Set(selection.map(\.isWalk)).count > 1,
          onDuplicate: duplicateSelectedDrives,
          onDelete: deleteSelectedDrives
        )
      }
    }
  }

  private func routeSection(_ section: RouteSection) -> some View {
    Section(section.title) {
      if isSelectMode {
        ForEach(section.rows.enumerated(), id: \.element.id) { index, row in
          Button {
            toggleSelection(for: row.route.id)
          } label: {
            RouteRowView(
              route: row.route,
              display: row.display(distanceMetres: distanceState.distance(for: row.route)),
              style: .list(isSelected: selectedDriveIDs.contains(row.route.id)),
              categoryLabel: row.categoryLabel
            )
          }
          .buttonStyle(.plain)
          .disabled(row.route.status != .finished)
          .accessibilityIdentifier("Drive row \(index)")
        }
      } else {
        ForEach(section.rows.enumerated(), id: \.element.id) { index, row in
          NavigationLink(value: row.route.id) {
            RouteRowView(
              route: row.route,
              display: row.display(distanceMetres: distanceState.distance(for: row.route)),
              categoryLabel: row.categoryLabel
            )
          }.accessibilityIdentifier("Drive row \(index)")
        }
        .onDelete { deleteDrives(at: $0, in: section) }
      }
    }
  }

  // MARK: - Actions

  private func updateRecordingTips(_ oldValue: Bool, _ isRecording: Bool) {
    if isRecording { exitSelectMode() }
    StatsPanelTip.isRecording = isRecording
    RecordButtonTip.isRecording = isRecording
  }

  private func updateRecordButtonTip(_ oldValue: Bool, _ isEmpty: Bool) {
    RecordButtonTip.hasDrives = !isEmpty
  }

  private func handleSpotlightActivity(_ activity: NSUserActivity) {
    guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return }
    openDrive(fromSpotlightIdentifier: identifier)
  }

  private func openSettings() {
    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
    openURL(url)
  }

  private func attemptManualRecord(isWalk: Bool) {
    if Driveline.isUITesting() || locationService.authorizationStatus == .authorizedAlways {
      startRecording(isWalk: isWalk)
    } else {
      pendingWalk = isWalk
      showingLocationPrimer = true
    }
  }

  private func startRecording(isWalk: Bool) {
    if isWalk {
      driveService.startWalk()
    } else {
      driveService.startDrive()
    }
  }

  private func enterSelectMode() {
    closeSelectedDrive()
    isSelectMode = true
    selectedDriveIDs = []
  }

  private func exitSelectMode() {
    isSelectMode = false
    selectedDriveIDs = []
  }

  private func triggerMerge() {
    let selectedDrives = selectedDrives.sorted { $0.startedAt < $1.startedAt }
    guard selectedDrives.count == 2, selectedDrives[0].isWalk == selectedDrives[1].isWalk else { return }
    mergeSelection = MergeSelection(routes: selectedDrives)
  }

  private func toggleSelection(for id: UUID) {
    if selectedDriveIDs.contains(id) {
      selectedDriveIDs.remove(id)
    } else {
      selectedDriveIDs.insert(id)
    }
  }

  private func duplicateSelectedDrives() {
    guard let copies = RouteDuplication.duplicate(selectedDrives, in: modelContext) else { return }
    exitSelectMode()
    Task {
      for copy in copies {
        await spotlightIndexingService.indexDrive(copy)
      }
    }
  }

  private func deleteDrives(_ routes: [Route]) {
    let ids = routes.map(\.persistentModelID)
    Task { _ = await driveBinService.moveToBin(ids) }
  }

  private func deleteSelectedDrives() {
    let selected = selectedDrives
    exitSelectMode()
    deleteDrives(selected)
  }

  private func deleteDrives(at indexSet: IndexSet, in section: RouteSection) {
    deleteDrives(indexSet.map { section.rows[$0].route })
  }

  private func openDrive(fromSpotlightIdentifier identifier: String) {
    guard let uuid = UUID(uuidString: identifier),
          let drive = drives.first(where: { $0.id == uuid }) else { return }
    selectedDriveID = drive.id
    preferredCompactColumn = .detail
  }

  private func openOdometer() {
    if isUsingInnerDisplay {
      showingOdometerSheet = true
      return
    }

    showingOdometer = true
    selectedDriveID = nil
    preferredCompactColumn = .detail
  }

  private func closeOdometer() {
    showingOdometer = false
    preferredCompactColumn = .sidebar
  }

  private func disconnectOdometerSetup() {
    if !adapterState.isSampling { adapterState.disconnect() }
  }

  private func closeSelectedDrive() {
    selectedDriveID = nil
    preferredCompactColumn = .sidebar
  }

  private func updateFullScreenMapPresentation(_ isPresented: Bool) {
    withAnimation {
      if isPresented {
        wasSidebarHiddenBeforeFullScreenMap = isSidebarHidden || columnVisibility == .detailOnly
        isFullScreenMapPresented = true
        columnVisibility = .detailOnly
      } else {
        columnVisibility = wasSidebarHiddenBeforeFullScreenMap ? .detailOnly : .all
        isFullScreenMapPresented = false
      }
    }
  }

  private func updateSidebarVisibilityPreference(
    _ oldValue: NavigationSplitViewVisibility,
    _ newValue: NavigationSplitViewVisibility
  ) {
    guard !isFullScreenMapPresented else { return }

    if newValue == .detailOnly {
      isSidebarHidden = true
    } else if newValue == .all || newValue == .doubleColumn {
      isSidebarHidden = false
    }
  }
}

// MARK: - HomeRouteStats

private struct HomeRouteStats: View {
  let routes: [Route]
  let distanceState: HomeDistanceState
  let activityFilter: HomeActivityFilter
  let isOnboardingPresented: Bool
  @Binding var statsScope: StatsScope

  var body: some View {
    let stats = statsScope == .last30Days
      ? RouteStats.recent(from: routes, distance: distanceState.distance)
      : RouteStats.allTime(from: routes, distance: distanceState.distance)
    let activeStatsPresenter = HomeStatsPresenter(stats: stats)
    HomeStatsPanelView(
      routeCountTitle: HomePresenter.routeCountTitle(for: activityFilter),
      driveCount: activeStatsPresenter.driveCount,
      distanceValue: activeStatsPresenter.distanceValue,
      distanceUnit: activeStatsPresenter.distanceUnit,
      scopeLabel: HomePresenter.statsScopeLabel(statsScope),
      isOnboardingPresented: isOnboardingPresented,
      onTap: { statsScope = statsScope == .last30Days ? .allTime : .last30Days }
    )
  }
}

// MARK: - HomeDetailPlaceholderView

private struct HomeDetailPlaceholderView: View {

  var body: some View {
    ContentUnavailableView {
      Label("Select a Drive", systemImage: Icons.Widgets.car)
    } description: {
      Text("Choose a drive to view its route and details.")
    }
    .accessibilityIdentifier("HomeDriveDetailPlaceholder")
  }
}

// MARK: - MergeSelection

private struct MergeSelection: Identifiable {

  // MARK: - Properties

  let id = UUID()
  let routes: [Route]
}

// MARK: - HomeToolbar

private struct HomeToolbar: ToolbarContent {

  // MARK: - Properties

  let isSelectMode: Bool
  let isSectionsEmpty: Bool
  let onExitSelectMode: () -> Void
  let onEnterSelectMode: () -> Void
  let onOpenSettings: () -> Void
  let onOpenFuelLog: () -> Void
  let onOpenBin: () -> Void
  let onOpenOdometer: () -> Void
  let onRecord: (Bool) -> Void

  // MARK: - Body

  var body: some ToolbarContent {
    ToolbarItem(placement: .topBarLeading) {
      if isSelectMode {
        Button.cancel { onExitSelectMode() }
      }
    }

    if !isSelectMode {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          RecordMenuActions(onRecord: onRecord)
        } label: {
          Image(systemName: Icons.Selection.record)
            .foregroundStyle(.red)
        }
        .accessibilityLabel(String(localized: "Record", comment: "Opens the drive and walk recording options"))
        .accessibilityIdentifier("NewDriveButton")
        .popoverTip(RecordButtonTip())
      }
      .visibilityPriority(.high)

      ToolbarItem(placement: .topBarTrailing) {
        Button("Fuel Log", systemImage: "fuelpump", action: onOpenFuelLog)
          .labelStyle(.iconOnly)
          .accessibilityIdentifier("OpenFuelLog")
      }

      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Button(
            String(localized: "Select Drives", comment: "Menu item to enter multiselect mode"),
            systemImage: "checkmark.circle"
          ) {
            onEnterSelectMode()
          }
          .disabled(isSectionsEmpty)

          Button("Bin", systemImage: "trash", action: onOpenBin)

          Button("OBD-II Adaptor", systemImage: "gauge.with.dots.needle.50percent", action: onOpenOdometer)

          Button(
            String(localized: "Settings", comment: "Menu item to open settings"),
            systemImage: "gear"
          ) {
            onOpenSettings()
          }
        } label: {
          Image(systemName: "ellipsis")
        }
        .accessibilityLabel(String(localized: "More options", comment: "Ellipsis menu accessibility label"))
      }

      DefaultToolbarItem(kind: .search, placement: .bottomBar)
    }
  }
}

// MARK: - RecordingScreenModifier

private struct RecordingScreenModifier: ViewModifier {

  // MARK: - Properties

  @Environment(RouteRecordingService.self) private var driveService

  // MARK: - Body

  func body(content: Content) -> some View {
    content.fullScreenCover(isPresented: Binding(
      get: { driveService.isRecording },
      set: { _ in }
    )) {
      RecordingView()
    }
  }
}

// MARK: - LocationPrimerModifier

private struct LocationPrimerModifier: ViewModifier {

  // MARK: - Properties

  @Environment(LocationService.self) private var locationService
  @Binding var isPresented: Bool
  let onStartDrive: () -> Void

  // MARK: - Body

  func body(content: Content) -> some View {
    content.fullScreenCover(isPresented: $isPresented) {
      LocationPermissionFlowView(
        initialStatus: locationService.authorizationStatus,
        onComplete: {
          isPresented = false
          onStartDrive()
        },
        onDismiss: { isPresented = false }
      )
      .environment(locationService)
    }
  }
}

// MARK: - AutomationSetupModifier

private struct AutomationSetupModifier: ViewModifier {

  // MARK: - Properties

  @Binding var isPresented: Bool
  @Binding var hasSeenAutomationSetup: Bool

  // MARK: - Body

  func body(content: Content) -> some View {
    content.fullScreenCover(isPresented: $isPresented) {
      AutomationSetupFlowView(
        onComplete: {
          var prefs = UserPreferences()
          prefs.setHasSeenAutomationSetup(true)
          hasSeenAutomationSetup = true
          isPresented = false
        }
      )
    }
  }
}

// MARK: - Preview

#Preview {
  let container = PreviewSampleData.previewContainer()
  PreviewSampleData.insertSampleDrives(in: container.mainContext)

  let locationService = LocationService()
  let locationDataRecorder = LocationDataRecorderService(locationService: locationService, modelContext: container.mainContext)
  let driveService = RouteRecordingService(modelContext: container.mainContext, locationService: locationService, locationDataRecorder: locationDataRecorder)

  let adapterState = AdapterState()
  let fuelLogService = FuelLogService(
    modelContext: container.mainContext, locationService: locationService, adapter: adapterState
  )

  return HomeView(isOnboardingPresented: false)
    .modelContainer(container)
    .environment(driveService)
    .environment(adapterState)
    .environment(fuelLogService)
    .environment(locationService)
    .environment(SpotlightIndexingService())
    .environment(RouteBinService(modelContainer: container, spotlight: SpotlightIndexingService()))
}
