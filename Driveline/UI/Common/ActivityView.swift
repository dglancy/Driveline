//
//  ActivityView.swift
//  Driveline
//
//  Created by Damien Glancy on 13/06/2026.
//

import SwiftUI
import UIKit

struct ActivityView: UIViewControllerRepresentable {

  // MARK: - Properties

  let activityItems: [Any]
  var onCompletion: ((Bool) -> Void)?

  // MARK: - UIViewControllerRepresentable

  func makeUIViewController(context: Context) -> UIActivityViewController {
    let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    controller.completionWithItemsHandler = { _, completed, _, error in
      onCompletion?(completed && error == nil)
    }
    return controller
  }

  func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
