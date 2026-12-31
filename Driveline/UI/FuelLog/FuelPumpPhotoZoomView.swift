//
//  FuelPumpPhotoZoomView.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import SwiftUI
import UIKit

struct FuelPumpPhotoZoomView: UIViewRepresentable {
  let data: Data

  func makeUIView(context: Context) -> PhotoScrollView {
    PhotoScrollView()
  }

  func updateUIView(_ scrollView: PhotoScrollView, context: Context) {
    scrollView.setPhoto(data)
  }

  final class PhotoScrollView: UIScrollView, UIScrollViewDelegate {
    private let photoView = UIView()
    private let imageView = UIImageView()
    private var photoData: Data?
    private var fittedViewport = CGSize.zero

    init() {
      super.init(frame: .zero)
      delegate = self
      contentInsetAdjustmentBehavior = .never
      addSubview(photoView)
      photoView.addSubview(imageView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
      fatalError("init(coder:) is unavailable")
    }

    func setPhoto(_ data: Data) {
      guard photoData != data else { return }
      photoData = data
      imageView.image = UIImage(data: data)
      fittedViewport = .zero
      setNeedsLayout()
    }

    override func layoutSubviews() {
      super.layoutSubviews()
      if fittedViewport != bounds.size {
        fitPhoto()
      }
      centerPhoto()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
      photoView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
      centerPhoto()
    }

    private func fitPhoto() {
      let viewport = bounds.size
      guard viewport.width > 0, viewport.height > 0,
            let image = imageView.image, image.size.width > 0, image.size.height > 0 else { return }
      fittedViewport = viewport

      // UIImage.size accounts for the image's orientation metadata.
      let imageSize = image.size
      let rotate = imageSize.width > imageSize.height && viewport.height > viewport.width
      let photoSize = rotate ? CGSize(width: imageSize.height, height: imageSize.width) : imageSize

      minimumZoomScale = 1
      maximumZoomScale = 1
      zoomScale = 1
      photoView.frame = CGRect(origin: .zero, size: photoSize)
      imageView.bounds = CGRect(origin: .zero, size: imageSize)
      imageView.center = CGPoint(x: photoSize.width / 2, y: photoSize.height / 2)
      imageView.transform = rotate ? CGAffineTransform(rotationAngle: .pi / 2) : .identity
      contentSize = photoSize

      let fittedScale = min(viewport.width / photoSize.width, viewport.height / photoSize.height)
      maximumZoomScale = max(1, fittedScale * 5)
      minimumZoomScale = fittedScale
      zoomScale = fittedScale
      contentOffset = .zero
    }

    private func centerPhoto() {
      photoView.center = CGPoint(
        x: max(bounds.width, contentSize.width) / 2,
        y: max(bounds.height, contentSize.height) / 2
      )
    }
  }
}
