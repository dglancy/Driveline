//
//  VideoPixelBufferRendererTests.swift
//  DrivelineTests
//
//  Created by Damien Glancy on 21/11/2026.
//

@testable import Driveline
import CoreVideo
import MapKit
import Testing
import UIKit

@Suite("VideoPixelBufferRenderer")
@MainActor
struct VideoPixelBufferRendererTests {

  @Test
  func snapshotRetryPolicyUsesBoundedBackoff() {
    let policy = VideoSnapshotRetryPolicy()

    #expect(policy.maximumAttempts == 4)
    #expect(policy.delay(afterFailedAttempt: 0, jitter: 0) == .milliseconds(500))
    #expect(policy.delay(afterFailedAttempt: 1, jitter: 0) == .milliseconds(1_500))
    #expect(policy.delay(afterFailedAttempt: 2, jitter: 0) == .milliseconds(4_000))
    #expect(policy.delay(afterFailedAttempt: 3, jitter: 0) == nil)
    #expect(policy.delay(afterFailedAttempt: 0, jitter: -10) == .milliseconds(400))
    #expect(policy.delay(afterFailedAttempt: 0, jitter: 10) == .milliseconds(600))
  }

  @Test
  func snapshotRetryPolicyRetriesOnlyTransientFailures() {
    let policy = VideoSnapshotRetryPolicy()
    let throttled = NSError(domain: MKErrorDomain, code: Int(MKError.Code.loadingThrottled.rawValue))
    let failedTiles = NSError(domain: "com.apple.maps.snapshot.failedtiles", code: -5)
    let timedOut = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)
    let invalidRequest = NSError(domain: NSURLErrorDomain, code: NSURLErrorBadURL)

    #expect(policy.shouldRetry(throttled))
    #expect(policy.shouldRetry(failedTiles))
    #expect(policy.shouldRetry(timedOut))
    #expect(!policy.shouldRetry(invalidRequest))
  }

  @Test
  func snapshotRetryPolicyFindsTransientUnderlyingFailure() {
    let policy = VideoSnapshotRetryPolicy()
    let underlying = NSError(domain: "kCFErrorDomainCFNetwork", code: 303)
    let wrapper = NSError(domain: "SnapshotWrapper", code: 1, userInfo: [NSUnderlyingErrorKey: underlying])

    #expect(policy.shouldRetry(wrapper))
  }

  @Test
  func videoExportUsesLandscapeFullHDLayout() {
    #expect(VideoExportLayout.size == CGSize(width: 1_920, height: 1_080))
    #expect(VideoExportLayout.size.width * 9 == VideoExportLayout.size.height * 16)
  }

  @Test
  func videoExportProgressUsesCompletedFramePercentage() {
    #expect(VideoExportProgress.percentage(completedFrameCount: 0, totalFrameCount: 240) == 0)
    #expect(VideoExportProgress.percentage(completedFrameCount: 1, totalFrameCount: 240) == 0)
    #expect(VideoExportProgress.percentage(completedFrameCount: 120, totalFrameCount: 240) == 50)
    #expect(VideoExportProgress.percentage(completedFrameCount: 240, totalFrameCount: 240) == 100)
    #expect(VideoExportProgress.percentage(completedFrameCount: 1, totalFrameCount: 0) == 0)
  }

  @Test
  func finishMarkerAppearsOnlyOnFinalFrame() {
    #expect(!VideoRouteMarkerVisibility.showsFinish(frameIndex: 0, frameCount: 24))
    #expect(!VideoRouteMarkerVisibility.showsFinish(frameIndex: 22, frameCount: 24))
    #expect(VideoRouteMarkerVisibility.showsFinish(frameIndex: 23, frameCount: 24))
    #expect(!VideoRouteMarkerVisibility.showsFinish(frameIndex: 0, frameCount: 0))
  }

  @Test
  func videoRenderingRequiresAnActiveApplication() {
    #expect(VideoExportForegroundPolicy.canRender(applicationState: .active))
    #expect(!VideoExportForegroundPolicy.canRender(applicationState: .inactive))
    #expect(!VideoExportForegroundPolicy.canRender(applicationState: .background))
  }

  @Test
  func routePathBreaksAroundOffscreenAndInvalidProjectedPoints() {
    let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
    let points = [
      CGPoint(x: 10, y: 10),
      CGPoint(x: 20, y: 20),
      CGPoint(x: -1_000, y: 50),
      CGPoint(x: 40, y: 40),
      CGPoint(x: 50, y: 50),
      CGPoint(x: CGFloat.infinity, y: 60),
      CGPoint(x: 70, y: 70)
    ]

    let segments = VideoRoutePathBuilder.visibleSegments(points: points, within: bounds)

    #expect(segments == [
      [CGPoint(x: 10, y: 10), CGPoint(x: 20, y: 20)],
      [CGPoint(x: 40, y: 40), CGPoint(x: 50, y: 50)]
    ])
  }

  @Test
  func routeCoordinateSequenceStreamsCompletedPrefixAndCurrentEndpoint() {
    let coordinates = [
      CLLocationCoordinate2D(latitude: 53.0, longitude: -6.0),
      CLLocationCoordinate2D(latitude: 53.1, longitude: -6.1),
      CLLocationCoordinate2D(latitude: 53.2, longitude: -6.2)
    ]
    let endpoint = CLLocationCoordinate2D(latitude: 53.15, longitude: -6.15)

    let result = Array(VideoRouteCoordinateSequence(
      coordinates: coordinates,
      completedSampleIndex: 1,
      endpoint: endpoint
    ))

    #expect(result.map(\.latitude) == [53.0, 53.1, 53.15])
    #expect(result.map(\.longitude) == [-6.0, -6.1, -6.15])
  }

  @Test
  func visiblePathPreservesBreaksBetweenOffscreenPoints() {
    let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
    let points = [
      CGPoint(x: 10, y: 10),
      CGPoint(x: 20, y: 20),
      CGPoint(x: -1_000, y: 50),
      CGPoint(x: 40, y: 40),
      CGPoint(x: 50, y: 50)
    ]

    let path = VideoRoutePathBuilder.visiblePath(points: points, within: bounds)

    #expect(path.cgPath.boundingBoxOfPath == CGRect(x: 10, y: 10, width: 40, height: 40))
    #expect(path.currentPoint == CGPoint(x: 50, y: 50))
  }

  @Test
  func vehicleMarkerIsDirectionNeutralDotCenteredOnCoordinate() {
    let center = CGPoint(x: 42, y: 24)
    let rect = VideoVehicleMarkerRenderer.markerRect(centeredAt: center)

    #expect(rect.midX == center.x)
    #expect(rect.midY == center.y)
    #expect(rect.width == rect.height)
  }

  @Test
  func rendererWritesBGRAChannelsInVideoBufferOrder() throws {
    let buffer = try makeBuffer(width: 2, height: 2)
    let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { context in
      UIColor(red: 1, green: 0, blue: 0, alpha: 1).setFill()
      context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
    }

    try VideoPixelBufferRenderer.draw(image, into: buffer)

    try buffer.withUnsafeBuffer { pixelBuffer in
      CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
      defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
      let bytes = try #require(CVPixelBufferGetBaseAddress(pixelBuffer)?.assumingMemoryBound(to: UInt8.self))
      #expect(bytes[0] == 0)
      #expect(bytes[1] == 0)
      #expect(bytes[2] == 255)
      #expect(bytes[3] == 255)
    }
  }

  @Test
  func rendererKeepsTopAndBottomRowsInDisplayOrder() throws {
    let buffer = try makeBuffer(width: 2, height: 2)
    let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { context in
      UIColor.red.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 2, height: 1))
      UIColor.blue.setFill()
      context.fill(CGRect(x: 0, y: 1, width: 2, height: 1))
    }

    try VideoPixelBufferRenderer.draw(image, into: buffer)

    try buffer.withUnsafeBuffer { pixelBuffer in
      CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
      defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
      let bytes = try #require(CVPixelBufferGetBaseAddress(pixelBuffer)?.assumingMemoryBound(to: UInt8.self))
      let bottomRowOffset = CVPixelBufferGetBytesPerRow(pixelBuffer)
      #expect(bytes[2] > 200)
      #expect(bytes[0] < 30)
      #expect(bytes[bottomRowOffset] > 200)
      #expect(bytes[bottomRowOffset + 2] < 30)
    }
  }

  @Test
  func rendererDrawsOverlayDirectlyIntoTopOfPixelBuffer() throws {
    let buffer = try makeBuffer(width: 4, height: 4)
    let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
    }

    try VideoPixelBufferRenderer.draw(image, into: buffer) {
      UIColor.red.setFill()
      UIBezierPath(rect: CGRect(x: 0, y: 0, width: 4, height: 1)).fill()
    }

    try buffer.withUnsafeBuffer { pixelBuffer in
      CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
      defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
      let bytes = try #require(CVPixelBufferGetBaseAddress(pixelBuffer)?.assumingMemoryBound(to: UInt8.self))
      let bottomRowOffset = CVPixelBufferGetBytesPerRow(pixelBuffer) * 3
      #expect(bytes[2] > 200)
      #expect(bytes[0] < 30)
      #expect(bytes[bottomRowOffset] > 200)
      #expect(bytes[bottomRowOffset + 2] > 200)
    }
  }

  @Test
  func rendererCanReuseFrameStorageAcrossScopedCompositions() throws {
    let buffer = try makeBuffer(width: 2, height: 2)
    let redImage = solidImage(color: .red)
    let blueImage = solidImage(color: .blue)

    try VideoPixelBufferRenderer.draw(redImage, into: buffer)
    try VideoPixelBufferRenderer.draw(blueImage, into: buffer)

    try buffer.withUnsafeBuffer { pixelBuffer in
      CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
      defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
      let bytes = try #require(CVPixelBufferGetBaseAddress(pixelBuffer)?.assumingMemoryBound(to: UInt8.self))
      #expect(bytes[0] == 255)
      #expect(bytes[1] == 0)
      #expect(bytes[2] == 0)
      #expect(bytes[3] == 255)
    }
  }

  private func makeBuffer(width: Int, height: Int) throws -> CVMutablePixelBuffer {
    let attributes = CVPixelBufferAttributes(rawAttributes: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height
    ])
    return try CVMutablePixelBuffer(try #require(CVPixelBufferCreationAttributes(attributes)))
  }

  private func solidImage(color: UIColor) -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { context in
      color.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
    }
  }
}
