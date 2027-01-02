//
//  PresentationTests.swift
//  Driveline
//
//  Created by Damien Glancy on 02/01/2027.
//

@testable import Driveline
import CoreLocation
import MapKit
import SwiftData
import SwiftUI
import Testing

@MainActor
struct PresentationTests {
  @Test(arguments: [CLAuthorizationStatus.notDetermined, .authorizedWhenInUse])
  func permissionFlowShowsSettingsForTheCurrentStepAfterDenial(status: CLAuthorizationStatus) throws {
    let service = LocationService()
    func render(_ view: some View) throws -> Data {
      let renderer = ImageRenderer(content: view.environment(service).frame(width: 390, height: 844))
      return try #require(renderer.uiImage?.pngData())
    }

    let flow = LocationPermissionFlowView(initialStatus: status, onComplete: {}, onDismiss: {})
    service.authorizationStatus = status
    let initial = try render(flow)
    service.authorizationStatus = .denied
    let denied = try render(flow)
    let foreground = try render(OnboardingLocationView(onNext: {}, onDismiss: {}))
    let background = try render(OnboardingAlwaysView(onNext: {}, onDismiss: {}))
    #expect(initial != denied)
    #expect(foreground != background)
    #expect(denied == (status == .authorizedWhenInUse ? background : foreground))
  }

  @Test func photoSectionReservesSpaceOnlyWhileScanningOrShowingAnAttachment() {
    func height(scanning: Bool, photo: Data?) -> CGFloat {
      let section = FuelStopPhotoSection(isScanning: scanning, thumbnail: photo, originalPhoto: photo)
      let host = UIHostingController(rootView: VStack { section })
      return host.sizeThatFits(in: CGSize(width: 360, height: 800)).height
    }
    #expect(height(scanning: false, photo: nil) == 0)
    #expect(height(scanning: true, photo: nil) >= 88)
    let photo = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60)).pngData { _ in }
    #expect(height(scanning: false, photo: photo) >= 88)
  }

  @Test(arguments: [false, true])
  func mapRequestUsesStopCoordinateAndDisplayTraits(dark: Bool) throws {
    let size = CGSize(width: 360, height: 230)
    let request = FuelStopMapRequest(latitude: 53.35, longitude: -6.26, size: size, scale: 3, isDark: dark)
    let options = request.options
    #expect(options.size == size)
    #expect(abs(options.region.center.latitude - request.latitude) < 0.0001)
    #expect(abs(options.region.center.longitude - request.longitude) < 0.0001)
    #expect(options.traitCollection.displayScale == 3)
    #expect(options.traitCollection.userInterfaceStyle == (dark ? .dark : .light))
    let configuration = try #require(options.preferredConfiguration as? MKStandardMapConfiguration)
    #expect(configuration.emphasisStyle == .muted)
  }

  @Test func previewRoutesIncludeFinishedAndOngoingExamples() throws {
    let container = PreviewSampleData.previewContainer()
    let context = container.mainContext
    PreviewSampleData.insertSampleDrives(in: context)
    let routes = try context.fetch(FetchDescriptor<Route>())
    #expect(routes.contains { $0.endedAt == nil && $0.orderedPositions.count == 1 })
    let finished = routes.filter { $0.endedAt != nil }
    #expect(!finished.isEmpty)
    for route in finished {
      #expect(route.orderedPositions.first?.timestamp == route.startedAt)
      #expect(route.orderedPositions.last?.timestamp == route.endedAt)
    }

    let detail = PreviewSampleData.sampleDrive(in: context)
    #expect(detail.orderedPositions.count == 8)
    #expect(detail.orderedPositions.first?.timestamp == detail.startedAt)
    #expect(detail.orderedPositions.last?.timestamp == detail.endedAt)
    #expect(detail.weatherReadings?.count == 2)
  }
}
