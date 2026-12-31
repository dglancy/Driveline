//
//  FuelPhotoShareController.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI
import UniformTypeIdentifiers

final class FuelPhotoShareController: UIViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
      .flatMap { $0.attachments ?? [] }
      .filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
    let provider = providers.count == 1 ? providers.first : nil
    let content = FuelPhotoShareView(load: {
      guard let provider,
            let identifier = provider.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true }) else {
        throw CocoaError(.fileReadUnsupportedScheme)
      }
      return try await withCheckedThrowingContinuation { continuation in
        _ = provider.loadFileRepresentation(forTypeIdentifier: identifier) { url, error in
          continuation.resume(with: Result {
            guard let url else { throw error ?? CocoaError(.fileReadUnknown) }
            return try Data(contentsOf: url)
          })
        }
      }
    }, finish: { [weak self] saved in
      if saved {
        self?.extensionContext?.completeRequest(returningItems: nil)
      } else {
        self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
      }
    })
    let host = UIHostingController(rootView: content)
    addChild(host)
    host.view.frame = view.bounds
    host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(host.view)
    host.didMove(toParent: self)
  }
}
