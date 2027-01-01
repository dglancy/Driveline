//
//  RecordingView.swift
//  Driveline
//
//  Created by Damien Glancy on 30/05/2026.
//

import SwiftData
import SwiftUI

struct RecordingView: View {

  // MARK: - Properties

  @Environment(RouteRecordingService.self) private var driveService
  @State private var showingFuelStop = false

  // MARK: - Body

  var body: some View {
    ZStack {
      Color(.systemBackground).ignoresSafeArea()
      GeometryReader { geometry in
        ScrollView {
          mainContent
            .frame(maxWidth: .infinity)
            .frame(minHeight: geometry.size.height)
        }
      }
    }
    .sheet(isPresented: $showingFuelStop) {
      NavigationStack { FuelStopEditor(driveID: driveService.drive?.id) }
    }
  }

  // MARK: - Private Views

  private var mainContent: some View {
    VStack(spacing: 0) {
      header
      Spacer()
      TimelineView(.periodic(from: .now, by: 1.0)) { _ in
        heroSection(presenter: RecordingStatsPresenter(driveService: driveService))
      }
      Spacer()
      batteryNote
      if driveService.drive?.isWalk == false {
        addFuelStopButton
      }
      Spacer()
      finishButton
        .offset(y: driveService.drive?.isWalk == false ? 20 : 0)
        .padding(.bottom, 42)
    }
  }

  private var header: some View {
    HStack {
      Spacer()
      recordingBadge
      Spacer()
    }
    .padding(.horizontal, 14)
    .padding(.top, 16)
  }

  private var recordingBadge: some View {
    HStack(spacing: 8) {
      PulsingDot(color: .red, size: 12)
      Text(String(localized: "RECORDING", comment: "Status badge text — translators may lowercase if appropriate"))
        .font(.footnote.weight(.bold))
        .foregroundStyle(Color.red)
        .tracking(1.4)
        .accessibilityLabel(String(localized: "Recording in progress", comment: "Status badge accessibility label"))
        .accessibilityIdentifier("RecordingBanner")
        .dynamicTypeSize(.large ... .xxxLarge)
    }
    .padding(.vertical, 7)
    .padding(.horizontal, 14)
    .background(Color(.secondarySystemBackground))
    .clipShape(Capsule())
  }

  private func heroSection(presenter: RecordingStatsPresenter) -> some View {
    VStack(spacing: 0) {
      Text(String(localized: "Elapsed", comment: "Label above the elapsed time timer on the recording screen"))
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color(.secondaryLabel))
        .tracking(1)
        .textCase(.uppercase)
        .padding(.bottom, 6)
        .accessibilityHidden(true)
        .accessibilityIdentifier("Elapsed")
        .dynamicTypeSize(.large ... .accessibility2)

      Text(presenter.elapsedDisplay)
        .font(.system(size: 74, weight: .semibold, design: .default).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .dynamicTypeSize(.large ... .accessibility3)
        .foregroundStyle(Color(.label))
        .accessibilityLabel(String(localized: "Elapsed time", comment: "Timer accessibility label"))
        .accessibilityIdentifier("ElapsedTime")
        .accessibilityValue(presenter.elapsedSpeechValue)

      VStack(spacing: -6) {
        Text(presenter.distanceValue)
          .font(.largeTitle.weight(.semibold))
          .monospacedDigit()
          .foregroundStyle(.primary)
          .accessibilityIdentifier("DistanceValue")
        Text(presenter.distanceUnit)
          .font(.title2.weight(.medium))
          .foregroundStyle(Color(.secondaryLabel))
          .accessibilityIdentifier("DistanceUnit")
          .dynamicTypeSize(.large ... .accessibility3)
      }
      .padding(.top, 22)

      secondaryStats(presenter: presenter)
        .padding(.top, 30)
    }
  }

  private func secondaryStats(presenter: RecordingStatsPresenter) -> some View {
    HStack(spacing: 0) {
      StatColumn(value: presenter.formattedPositionCount,
                 label: String(localized: "logged",
                               comment: "Label for the count of GPS positions logged during a drive"),
                 valueAccessibilityIdentifier: "PositionsCountValue",
                 labelAccessibilityIdentifier: "PositionCountLabel")
      Divider().frame(height: 36)
      StatColumn(value: presenter.startedAt, label: String(localized: "started", comment: "Label for the time the drive started"),
                 valueAccessibilityIdentifier: "DriveStartedAtValue",
                 labelAccessibilityIdentifier: "DriveStartedAtLabel")
    }
    .frame(maxWidth: 280)
  }

  private var batteryNote: some View {
    HStack(spacing: 11) {
      Image(systemName: Icons.Recording.battery)
        .font(.title2)
        .foregroundStyle(Color(.secondaryLabel))
      Text(driveService.drive?.isWalk == true
        ? String(localized: "Running in the background to save battery. Your full walk map appears here when the walk ends.")
        : String(localized: "Running in the background to save battery. Your full drive map appears here when the drive ends.", comment: "Battery saving note shown on the recording screen while a drive is in progress"))
        .font(.footnote)
        .foregroundStyle(Color(.secondaryLabel))
        .lineSpacing(4)
        .accessibilityIdentifier("BatteryExplanation")
        .dynamicTypeSize(.xSmall ... .xxLarge)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 15)
    .padding(.vertical, 13)
    .background(Color(.secondarySystemFill))
    .clipShape(RoundedRectangle(cornerRadius: 14))
    .padding(.horizontal, 20)
    .padding(.bottom, 18)
  }

  private var addFuelStopButton: some View {
    Button("Add Fuel Stop", systemImage: "plus") { showingFuelStop = true }
      .labelStyle(.titleAndIcon)
      .buttonStyle(.bordered)
      .accessibilityIdentifier("RecordingLogFuelStop")
  }

  private var finishButton: some View {
    let isWalk = driveService.drive?.isWalk == true
    return RecordingControlButton(
      iconName: Icons.Recording.stop,
      label: isWalk ? String(localized: "Finish Walk") : String(localized: "Finish Drive", comment: "Finish drive button label"),
      labelAccessibilityIdentifier: "FinishDrive",
      buttonAccessibilityIdentifier: "FinishDriveButton",
      background: .red,
      iconColor: .white,
      action: {
        Task {
          if isWalk {
            await driveService.finishWalk()
          } else {
            await driveService.finishDrive()
          }
        }
      }
    )
  }

}

// MARK: - Subviews

private struct RecordingControlButton: View {

  // MARK: - Types

  enum Background {
    case fill(Color, stroke: Color)
    case red
  }

  // MARK: - Properties

  let iconName: String
  let label: String
  let labelAccessibilityIdentifier: String
  let buttonAccessibilityIdentifier: String
  let background: Background
  let iconColor: Color
  let action: () -> Void

  // MARK: - Body

  var body: some View {
    VStack(spacing: 9) {
      Button(action: action) {
        ZStack {
          switch background {
          case .fill(let fillColor, let strokeColor):
            Circle()
              .fill(fillColor)
              .overlay(Circle().stroke(strokeColor, lineWidth: 2))
          case .red:
            Circle()
              .fill(Color.red)
              .shadow(color: .red.opacity(0.35), radius: 10, y: 6)
          }
          Image(systemName: iconName)
            .font(.title)
            .foregroundStyle(iconColor)
        }
        .frame(width: 76, height: 76)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(label)
      .accessibilityIdentifier(buttonAccessibilityIdentifier)
      .dynamicTypeSize(.large ... .xxxLarge)

      Text(label)
        .font(.footnote)
        .foregroundStyle(Color(.secondaryLabel))
        .accessibilityHidden(true)
        .accessibilityIdentifier(labelAccessibilityIdentifier)
        .dynamicTypeSize(.large ... .accessibility2)
    }
  }

}

private struct StatColumn: View {

  // MARK: - Properties

  let value: String
  let label: String
  let valueAccessibilityIdentifier: String
  let labelAccessibilityIdentifier: String

  // MARK: - Body

  var body: some View {
    VStack(spacing: 2) {
      Text(value)
        .font(.title3.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(Color(.label))
        .accessibilityIdentifier(valueAccessibilityIdentifier)
        .dynamicTypeSize(.large ... .xLarge)
      Text(label)
        .font(.caption)
        .foregroundStyle(Color(.secondaryLabel))
        .accessibilityIdentifier(labelAccessibilityIdentifier)
        .dynamicTypeSize(.large ... .xxxLarge)
    }
    .frame(maxWidth: .infinity)
  }
}

// MARK: - Preview

#Preview {
  let container = PreviewSampleData.previewContainer()
  let locationService = LocationService()
  let locationDataRecorder = LocationDataRecorderService(locationService: locationService, modelContext: container.mainContext)
  let drive = Route(name: "Morning Drive", trigger: .automatic)
  let driveService = RouteRecordingService(
    modelContext: container.mainContext,
    locationService: locationService,
    locationDataRecorder: locationDataRecorder,
    initialRoute: drive
  )
  let fuelLogService = FuelLogService(
    modelContext: container.mainContext, locationService: locationService, adapter: AdapterState()
  )
  RecordingView()
    .modelContainer(container)
    .environment(fuelLogService)
    .environment(driveService)
}
