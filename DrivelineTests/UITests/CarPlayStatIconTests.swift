//
//  CarPlayStatIconTests.swift
//  Driveline
//
//  Created by Damien Glancy on 13/12/2026.
//

#if os(iOS)
import CarPlay
import Testing
import UIKit
@testable import Driveline

@MainActor
struct CarPlayStatIconTests {

    // MARK: - Tests

    @Test
    func gridIconsContainColoredPixelsAfterCarPlayConversion() throws {
        let presenter = CarPlayDrivePresenter(drive: Drive())
        for item in presenter.items {
            let image = CarPlayStatIcon.image(for: item)
            #expect(!image.isSymbolImage)
            #expect(image.renderingMode == .alwaysOriginal)
            let button = CPGridButton(titleVariants: item.gridTitleVariants, image: image)
            let bitmap = try #require(button.image.cgImage)
            let width = bitmap.width
            let height = bitmap.height
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            let colored = try pixels.withUnsafeMutableBytes { bytes in
                let context = try #require(CGContext(
                    data: bytes.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
                context.draw(bitmap, in: CGRect(x: 0, y: 0, width: width, height: height))
                let values = bytes.bindMemory(to: UInt8.self)
                return stride(from: 0, to: values.count, by: 4).contains { offset in
                    let red = Int(values[offset])
                    let green = Int(values[offset + 1])
                    let blue = Int(values[offset + 2])
                    return values[offset + 3] > 128 && max(red, green, blue) - min(red, green, blue) > 30
                }
            }
            #expect(colored, "CarPlay icon must retain colored pixels for \(item.title)")
        }
    }
}
#endif
