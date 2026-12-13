//
//  CarPlayStatIcon.swift
//  Driveline
//
//  Created by Damien Glancy on 13/12/2026.
//

#if os(iOS)
import UIKit

@MainActor
enum CarPlayStatIcon {

    // MARK: - Rendering

    static func image(for item: CarPlayDrivePresenter.Item) -> UIImage {
        let configuration = UIImage.SymbolConfiguration(pointSize: 32, weight: .regular)
        guard let symbol = UIImage(systemName: item.symbolName, withConfiguration: configuration) else { return UIImage() }
        let color: UIColor
        switch item.group {
        case .journey: color = .systemBlue
        case .speed: color = .systemOrange
        case .elevation: color = .systemGreen
        case .location: color = .systemPurple
        }
        let tinted = symbol.withTintColor(color, renderingMode: .alwaysOriginal)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: symbol.size, format: format)
        return renderer.image { _ in
            tinted.draw(in: CGRect(origin: .zero, size: symbol.size))
        }.withRenderingMode(.alwaysOriginal)
    }
}
#endif
