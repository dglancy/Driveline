//
//  FuelStopPhotoSection.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import AVFoundation
import PhotosUI
import SwiftUI

struct FuelStopPhotoSection: View {
  @State private var selection: PhotosPickerItem?
  @Binding var cameraRequest: FuelStopCameraRequest
  let photoState: FuelStopPhotoState
  let apply: (PumpPhotoScan, Bool) -> Void

  var body: some View {
    Section {
      if UIImagePickerController.isSourceTypeAvailable(.camera) {
        Button("Take Photo", systemImage: "camera") {
          cameraRequest = .requestingPermission
        }
        .disabled(cameraRequest != .idle)
      }
      PhotosPicker(selection: $selection, matching: .images, preferredItemEncoding: .current) {
        Label("Choose Photo", systemImage: "photo")
      }
      if photoState.isScanning { ProgressView("Scanning Photo…") }
      if let image = photoState.image { FuelPumpPhoto(data: image) }
    }
    .onChange(of: selection) { _, item in
      guard let item else { return }
      photoState.scan(
        historical: true,
        load: { try await item.loadTransferable(type: Data.self) },
        apply: { apply($0, true) }
      )
      selection = nil
    }
  }
}

struct FuelStopPhotoPresentation: ViewModifier {
  @Environment(FuelLogService.self) private var fuelLogService
  @Environment(\.scenePhase) private var scenePhase
  @State private var showingCamera = false
  @State private var showingCameraPermission = false
  @Binding var cameraRequest: FuelStopCameraRequest
  @Bindable var photoState: FuelStopPhotoState
  let apply: (PumpPhotoScan, Bool) -> Void

  func body(content: Content) -> some View {
    content
      .task(id: cameraRequest == .requestingPermission) {
        guard cameraRequest == .requestingPermission else { return }
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        guard !Task.isCancelled else { return }
        cameraRequest = granted ? .ready : .idle
        showingCameraPermission = !granted
      }
      .onChange(of: cameraRequest.canPresent(in: scenePhase)) {
        guard cameraRequest.beginPresentation(in: scenePhase) else { return }
        showingCamera = true
      }
      .fullScreenCover(isPresented: $showingCamera, onDismiss: { cameraRequest = .idle }) {
        FuelStopCamera(capture: capture) {
          showingCamera = false
        }
        .ignoresSafeArea()
      }
      .alert("Unable to Read Photo", isPresented: $photoState.hasError) {
        Button("OK", role: .cancel) {}
      }
      .alert("Take Photo", isPresented: $showingCameraPermission) {
        Button("OK", role: .cancel) {}
      } message: {
        Text("Allow camera access in Settings to take a pump photo.")
      }
  }

  private func capture(_ data: Data?) {
    showingCamera = false
    photoState.scan(historical: false, load: { data }, apply: { apply($0, false) })
    if let data {
      Task {
        let location = await fuelLogService.captureLocation()
        await FuelStopPhotoLibrary.save(data, location: location)
      }
    }
  }
}

enum FuelStopCameraRequest {
  case idle
  case requestingPermission
  case ready
  case presenting

  func canPresent(in scenePhase: ScenePhase) -> Bool {
    self == .ready && scenePhase == .active
  }

  mutating func beginPresentation(in scenePhase: ScenePhase) -> Bool {
    guard canPresent(in: scenePhase) else { return false }
    self = .presenting
    return true
  }
}

private struct FuelStopCamera: UIViewControllerRepresentable {
  let capture: (Data?) -> Void
  let cancel: () -> Void

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let controller = UIImagePickerController()
    controller.sourceType = .camera
    controller.delegate = context.coordinator
    return controller
  }

  func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

  func makeCoordinator() -> Coordinator { Coordinator(camera: self) }

  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let camera: FuelStopCamera

    init(camera: FuelStopCamera) {
      self.camera = camera
    }

    func imagePickerController(
      _ picker: UIImagePickerController,
      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      camera.capture((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95))
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
      camera.cancel()
    }
  }
}
