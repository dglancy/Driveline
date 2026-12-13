//
//  CarPlaySceneDelegate.swift
//  Driveline
//
//  Created by Damien Glancy on 13/12/2026.
//

#if os(iOS)
import CarPlay

@MainActor
final class CarPlaySceneDelegate: NSObject, CPTemplateApplicationSceneDelegate {

    // MARK: - Properties

    static var driveServiceProvider: (() -> DriveRecordingService)?

    private var driveService: DriveRecordingService?
    private var interfaceController: CPInterfaceController?
    private(set) var informationTemplate: CPInformationTemplate?
    private(set) var gridTemplate: CPGridTemplate?
    private var refreshTask: Task<Void, Never>?
    private var isFinishing = false
    private var displayedDriveID: UUID?
    private var displayedItems: [CarPlayDrivePresenter.Item] = []

    // MARK: - Scene Lifecycle

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        guard let service = Self.driveServiceProvider?() else {
            Log.lifecycle.error("CarPlay connected before recording service was available")
            return
        }
        connect(driveService: service)
        self.interfaceController = interfaceController
        if let root = gridTemplate as CPTemplate? ?? informationTemplate {
            show(root)
        }
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        disconnect()
    }

    // MARK: - Actions

    func connect(driveService: DriveRecordingService) {
        disconnect()
        self.driveService = driveService
        refresh()
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
                guard let self else { return }
                self.refresh()
            }
        }
    }

    func disconnect() {
        refreshTask?.cancel()
        refreshTask = nil
        interfaceController = nil
        informationTemplate = nil
        gridTemplate = nil
        driveService = nil
        displayedItems = []
        displayedDriveID = nil
    }

    func refresh() {
        guard let driveService else { return }
        let presenter = CarPlayDrivePresenter(drive: driveService.drive)
        guard presenter.isRecording else {
            showIdle(presenter)
            return
        }
        let isNewGrid = gridTemplate == nil
        let grid = gridTemplate ?? CPGridTemplate(title: presenter.title, gridButtons: [])
        gridTemplate = grid
        informationTemplate = nil
        if displayedItems.count != presenter.items.count || grid.gridButtons.isEmpty {
            let buttons = presenter.items.map { item in
                CPGridButton(
                    titleVariants: item.gridTitleVariants,
                    image: CarPlayStatIcon.image(for: item)
                )
            }
            grid.updateGridButtons(buttons)
        } else {
            for (index, item) in presenter.items.enumerated() where item != displayedItems[index] {
                grid.gridButtons[index].updateTitleVariants(item.gridTitleVariants)
            }
        }
        displayedItems = presenter.items
        updateEndDriveButton(on: grid, driveID: driveService.drive?.id)
        if isNewGrid { show(grid) }
    }

    func startDrive() {
        guard let driveService, !driveService.isRecording else { return }
        driveService.startDrive()
        refresh()
    }

    func endDrive() async {
        guard !isFinishing, let driveService, driveService.isRecording else { return }
        isFinishing = true
        refresh()
        await driveService.finishDrive()
        isFinishing = false
        refresh()
    }

    // MARK: - Templates

    private func showIdle(_ presenter: CarPlayDrivePresenter) {
        guard informationTemplate == nil else { return }
        let template = CPInformationTemplate(
            title: presenter.title,
            layout: .leading,
            items: presenter.items.map { CPInformationItem(title: $0.title, detail: $0.detail) },
            actions: [
                CPTextButton(title: CarPlayDrivePresenter.startDriveTitle, textStyle: .confirm) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.startDrive()
                    }
                }
            ]
        )
        informationTemplate = template
        gridTemplate = nil
        displayedItems = []
        displayedDriveID = nil
        show(template)
    }

    private func updateEndDriveButton(on grid: CPGridTemplate, driveID: UUID?) {
        guard !isFinishing else {
            grid.trailingNavigationBarButtons = []
            return
        }
        guard grid.trailingNavigationBarButtons.isEmpty || displayedDriveID != driveID else { return }
        displayedDriveID = driveID
        grid.trailingNavigationBarButtons = [
            CPBarButton(title: CarPlayDrivePresenter.endDriveTitle) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.driveService?.drive?.id == driveID else { return }
                    await self.endDrive()
                }
            }
        ]
    }

    private func show(_ template: CPTemplate) {
        interfaceController?.setRootTemplate(template, animated: false) { _, error in
            if let error {
                Log.lifecycle.error("Unable to display CarPlay interface: \(error.localizedDescription)")
            }
        }
    }
}
#endif
