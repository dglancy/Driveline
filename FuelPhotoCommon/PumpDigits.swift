//
//  PumpDigits.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import CoreGraphics
import Foundation

nonisolated enum PumpDigits {
  static func read(_ image: CGImage, light: Bool) -> Set<String> {
    let height = 100
    let width = image.width * height / image.height
    guard (80...900).contains(width) else { return [] }
    var pixels = [UInt8](repeating: 0, count: width * height)
    let drawn = pixels.withUnsafeMutableBytes { buffer in
      guard let context = CGContext(
        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0
      ) else { return false }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drawn else { return [] }
    let contrast = localContrast(pixels, width: width, light: light)
    var results = Set<String>()
    for threshold in [5, 9, 15, 24, 36, 55] {
      let mask = contrast.map { $0 > threshold }
      let spans = digitSpans(mask, width: width)
      var digits = ""
      for span in spans {
        guard span.lowerBound > 1, span.upperBound < width - 2, span.count >= 4, span.count <= 80 else { continue }
        if let digit = decode(span, mask: mask, width: width) { digits.append(digit) }
      }
      if (3...6).contains(digits.count) { results.insert(digits) }
    }
    return results
  }

  private static func digitSpans(_ mask: [Bool], width: Int) -> [ClosedRange<Int>] {
    let columns = (0..<width).filter { x in
      var count = 0
      for y in 5..<79 where mask[y * width + x] { count += 1 }
      return count >= 3
    }
    var spans = [ClosedRange<Int>]()
    for x in columns {
      if let last = spans.last, x - last.upperBound <= 2 {
        spans[spans.count - 1] = last.lowerBound...x
      } else {
        spans.append(x...x)
      }
    }
    return spans
  }

  // Subtract the surrounding LCD brightness to compensate for reflections and uneven backlights.
  private static func localContrast(_ pixels: [UInt8], width: Int, light: Bool) -> [Int] {
    let stride = width + 1
    var sums = [Int](repeating: 0, count: stride * 101)
    for y in 0..<100 {
      var row = 0
      for x in 0..<width {
        row += Int(pixels[y * width + x])
        sums[(y + 1) * stride + x + 1] = sums[y * stride + x + 1] + row
      }
    }
    return pixels.indices.map { index in
      let x = index % width
      let y = index / width
      let left = max(0, x - 12), right = min(width, x + 13)
      let top = max(0, y - 12), bottom = min(100, y + 13)
      let sum = sums[bottom * stride + right] - sums[bottom * stride + left]
        - sums[top * stride + right] + sums[top * stride + left]
      let delta = Int(pixels[index]) - sum / ((right - left) * (bottom - top))
      return light ? delta : -delta
    }
  }

  private static func decode(_ span: ClosedRange<Int>, mask: [Bool], width: Int) -> Character? {
    let rows = (6..<94).filter { y in span.contains { mask[y * width + $0] } }
    guard let top = rows.first, let bottom = rows.last, bottom - top > 45, rows.count > 30 else { return nil }
    if span.count * 4 < bottom - top { return "1" }
    func active(_ x: Int, _ y: Int) -> Bool {
      let midX = span.lowerBound + span.count * x / 100
      let midY = top + (bottom - top) * y / 100
      let radius = max(2, span.count / 7)
      for row in (midY - 5)...(midY + 5) where (0..<100).contains(row) {
        let range = max(span.lowerBound, midX - radius)...min(span.upperBound, midX + radius)
        if range.filter({ mask[row * width + $0] }).count >= radius { return true }
      }
      return false
    }
    let segments = [active(53, 6), active(87, 25), active(83, 75), active(47, 94),
                    active(13, 75), active(17, 25), active(50, 50)]
    let key = segments.reduce(0) { $0 * 2 + ($1 ? 1 : 0) }
    if key == 109, span.count * 3 < bottom - top { return "1" }
    return [126: "0", 48: "1", 109: "2", 121: "3", 51: "4", 91: "5", 95: "6",
            114: "7", 112: "7", 127: "8", 123: "9"][key]
  }
}
