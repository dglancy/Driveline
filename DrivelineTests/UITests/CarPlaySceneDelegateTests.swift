//
//  CarPlaySceneDelegateTests.swift
//  Driveline
//
//  Created by Damien Glancy on 13/12/2026.
//

#if os(iOS)
import CarPlay
import Testing
@testable import Driveline

@MainActor
final class CarPlaySceneDelegateTests: SwiftDataBaseTestCase {

    // MARK: - Tests

    @Test
    func connectionReflectsPhoneRecordingAndDisconnectDoesNotEndIt() {
        let service = makeService()
        let delegate = CarPlaySceneDelegate()
        delegate.connect(driveService: service)
        #expect(delegate.informationTemplate?.items.count == 1)
        #expect(delegate.informationTemplate?.actions.first?.title == CarPlayDrivePresenter.startDriveTitle)
        service.startDrive()
        delegate.refresh()
        #expect(delegate.gridTemplate?.gridButtons.count == 8)
        #expect(delegate.gridTemplate?.trailingNavigationBarButtons.count == 1)
        delegate.disconnect()
        #expect(delegate.informationTemplate == nil)
        #expect(service.isRecording)
    }

    @Test
    func startDriveStartsSharedRecordingAndShowsStats() {
        let service = makeService()
        let delegate = CarPlaySceneDelegate()
        delegate.connect(driveService: service)
        defer { delegate.disconnect() }

        delegate.startDrive()

        #expect(service.isRecording)
        #expect(delegate.informationTemplate == nil)
        #expect(delegate.gridTemplate?.gridButtons.count == 8)
    }

    @Test
    func endDriveFinishesSharedRecordingAndReturnsToIdle() async throws {
        let service = makeService()
        service.startDrive()
        let drive = try #require(service.drive)
        let delegate = CarPlaySceneDelegate()
        delegate.connect(driveService: service)
        defer { delegate.disconnect() }
        await delegate.endDrive()
        #expect(!service.isRecording)
        #expect(drive.status == .finished)
        #expect(drive.endedAt != nil)
        #expect(delegate.informationTemplate?.actions.first?.title == CarPlayDrivePresenter.startDriveTitle)
        #expect(delegate.informationTemplate?.items.count == 1)
        await delegate.endDrive()
        #expect(!service.isRecording)
    }

    @Test
    func reconnectRestoresCurrentDriveAndPhoneStopRemovesAction() async {
        let service = makeService()
        service.startDrive()
        let delegate = CarPlaySceneDelegate()
        delegate.connect(driveService: service)
        delegate.disconnect()
        delegate.connect(driveService: service)
        defer { delegate.disconnect() }
        #expect(delegate.gridTemplate?.gridButtons.count == 8)
        await service.finishDrive()
        delegate.refresh()
        #expect(delegate.informationTemplate?.actions.first?.title == CarPlayDrivePresenter.startDriveTitle)
        #expect(delegate.informationTemplate?.items.count == 1)
    }

    @Test
    func gridUpdatesValuesThroughTemplateRefresh() throws {
        let service = makeService()
        service.startDrive()
        let delegate = CarPlaySceneDelegate()
        delegate.connect(driveService: service)
        defer { delegate.disconnect() }
        let grid = try #require(delegate.gridTemplate)
        let button = try #require(grid.gridButtons.first)
        let originalTitle = button.titleVariants
        service.drive?.accumulatedDistanceMetres = 25_000
        delegate.refresh()
        #expect(delegate.gridTemplate === grid)
        #expect(grid.gridButtons.first !== button)
        #expect(grid.gridButtons.first?.titleVariants != originalTitle)
        #expect(grid.gridButtons.count <= CPGridTemplateMaximumItems)
        let presenter = CarPlayDrivePresenter(drive: service.drive)
        for (index, item) in presenter.items.enumerated() {
            #expect(UIImage(systemName: item.symbolName) != nil)
            #expect(CarPlayStatIcon.image(for: item).renderingMode == .alwaysOriginal)
            #expect(grid.gridButtons[index].image.size.width > 0)
            #expect(grid.gridButtons[index].titleVariants[0].contains(item.title))
            if index != 1 && index != 2 {
                #expect(grid.gridButtons[index].titleVariants == item.gridTitleVariants)
            }
            #expect(item.gridTitleVariants[0].contains(item.title))
            #expect(item.gridTitleVariants[0].contains(item.detail))
        }
        #expect(grid.trailingNavigationBarButtons.first?.title == CarPlayDrivePresenter.endDriveTitle)
        #expect(delegate.informationTemplate == nil)
        delegate.disconnect()
        #expect(delegate.gridTemplate == nil)
    }

    // MARK: - Helpers

    private func makeService() -> DriveRecordingService {
        let locationService = LocationService(
            streamProvider: MockLocationStreamProvider(),
            sessionProvider: MockBackgroundActivitySessionProvider()
        )
        return DriveRecordingService(
            modelContext: context!,
            locationService: locationService,
            locationDataRecorder: MockLocationDataRecorderService(),
            geocodingService: MockGeocodingService(),
            weatherService: MockWeatherFetchService()
        )
    }
}
#endif
