//
//  PumpPanels.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import CoreGraphics
import Foundation

nonisolated extension PumpDisplay {
  init?(panelsIn image: CGImage, observations: [Observation]) {
    guard observations.contains(where: { $0.candidates.contains { $0.lowercased().contains("pence per litre") } }),
          let panels = PumpPanels.detect(in: image) else { return nil }
    let sale = panels.sale
    let rowHeight = sale.height / 2
    total = Row(CGRect(x: sale.minX, y: sale.midY, width: sale.width, height: rowHeight))
    volume = Row(CGRect(x: sale.minX, y: sale.minY, width: sale.width, height: rowHeight))
    prices = [Row(panels.price)]
    currency = "GBP"
    priceScale = 1_000
    lightDigits = false
  }
}

private nonisolated enum PumpPanels {
  static func detect(in image: CGImage) -> (sale: CGRect, price: CGRect)? {
    let longest = max(image.width, image.height)
    let width = image.width * 640 / longest
    let height = image.height * 640 / longest
    guard width > 0, height > 0, let context = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0
    ), let data = context.data else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let pixels = data.assumingMemoryBound(to: UInt8.self)
    let transform = CGAffineTransform(scaleX: 1 / CGFloat(width), y: 1 / CGFloat(height))
    // Color conversion can shift the LCD background below the initial brightness cutoff.
    for threshold: UInt8 in [145, 125, 155, 135] {
      guard !Task.isCancelled else { return nil }
      var mask = (0..<(width * height)).map { pixels[$0] >= threshold }
      let panels = rectangles(in: &mask, width: width, height: height)
      if let pair = matchingPanels(in: panels) {
        return (pair.sale.applying(transform), pair.price.applying(transform))
      }
    }
    return nil
  }

  private static func matchingPanels(in panels: [CGRect]) -> (sale: CGRect, price: CGRect)? {
    var match: (CGRect, CGRect)?
    // The smaller price LCD sits below the two sale rows and shares their right edge.
    for sale in panels {
      for price in panels where (0.25...0.6).contains(price.width / sale.width)
        && abs(price.maxX - sale.maxX) < sale.width * 0.1
        && (0...0.8).contains((sale.minY - price.maxY) / sale.height) {
        guard match == nil else { return nil }
        match = (sale, price)
      }
    }
    return match
  }

  private static func rectangles(in mask: inout [Bool], width: Int, height: Int) -> [CGRect] {
    var panels = [CGRect]()
    for index in mask.indices where mask[index] {
      guard !Task.isCancelled else { return [] }
      var stack = [index]
      mask[index] = false
      var left = index % width, right = left, top = index / width, bottom = top
      var count = 0
      while let pixel = stack.popLast() {
        let x = pixel % width, y = pixel / width
        left = min(left, x)
        right = max(right, x)
        top = min(top, y)
        bottom = max(bottom, y)
        count += 1
        for neighbor in [pixel - width, pixel + width, pixel - 1, pixel + 1]
          where mask.indices.contains(neighbor) && mask[neighbor] && abs(neighbor % width - x) <= 1 {
          mask[neighbor] = false
          stack.append(neighbor)
        }
      }
      let boxWidth = right - left + 1, boxHeight = bottom - top + 1
      guard boxHeight >= 8, (1.5...3.5).contains(Double(boxWidth) / Double(boxHeight)),
            count * 2 > boxWidth * boxHeight else { continue }
      panels.append(CGRect(x: left, y: height - bottom - 1, width: boxWidth, height: boxHeight))
    }
    return panels
  }
}
