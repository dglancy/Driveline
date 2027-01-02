//
//  ExportRouteVideo.swift
//  Driveline
//
//  Created by Damien Glancy on 21/11/2026.
//

@preconcurrency import AVFoundation
import CoreVideo
@preconcurrency import MapKit
import UIKit

@MainActor
final class ExportRouteVideo: ExportingRoute {

  // MARK: - Properties

  private let preferences: UserPreferences
  private let progressHandler: @MainActor @Sendable (Double) -> Void
  private let snapshotRetryPolicy = VideoSnapshotRetryPolicy()

  // MARK: - Lifecycle

  init(
    preferences: UserPreferences = UserPreferences(),
    progressHandler: @escaping @MainActor @Sendable (Double) -> Void = { _ in }
  ) {
    self.preferences = preferences
    self.progressHandler = progressHandler
  }

  // MARK: - Actions

  func export(route: Route) async throws -> URL {
    Log.ui.info("A drive was selected for MP4 export: \(route.startedAt)")
    let positions = route.orderedPositions
    guard !positions.isEmpty else { throw ExportError.emptyDrive }

    let samples = positions.map {
      CinematicRouteSample(coordinate: $0.location.coordinate, timestamp: $0.timestamp)
    }
    let plan = CinematicRoutePlan(samples: samples)
    let frames = plan.frames()
    let presentationCoordinates = plan.samples.map(\.coordinate)
    guard !frames.isEmpty else { throw ExportError.videoPreparationFailure }

    let outputURL = ExportRouteFileNamingService.fileURL(for: route, type: .mp4)
    try? FileManager.default.removeItem(at: outputURL)
    try await encode(
      frames: frames,
      coordinates: presentationCoordinates,
      startLabel: route.startPlaceName ?? String(localized: "Start", comment: "Export video start marker label"),
      finishLabel: route.endPlaceName ?? String(localized: "Finish", comment: "Export video finish marker label"),
      outputURL: outputURL
    )
    return outputURL
  }

  // MARK: - Private

  private func encode(
    frames: [CinematicRouteFrame],
    coordinates: [CLLocationCoordinate2D],
    startLabel: String,
    finishLabel: String,
    outputURL: URL
  ) async throws {
    progressHandler(0)
    let configuration = VideoExportRenderConfiguration(
      size: VideoExportLayout.size,
      driveWidth: preferences.driveWidth,
      alwaysUseLightMapAppearance: preferences.alwaysUseLightMapAppearance,
      framesPerSecond: CinematicRoutePlan.framesPerSecond,
      startSystemName: Icons.Drive.startMarker,
      finishSystemName: Icons.Drive.finishFlag
    )
    try await waitForForeground()
    let snapshot = try await snapshot(for: coordinates, configuration: configuration)
    let progressHandler = progressHandler
    try await Task.detached {
      try await self.encodeFrames(
        frames,
        coordinates: coordinates,
        startLabel: startLabel,
        finishLabel: finishLabel,
        outputURL: outputURL,
        snapshot: snapshot,
        configuration: configuration,
        progressHandler: progressHandler
      )
    }.value
  }

  nonisolated func encodeFrames(
    _ frames: [CinematicRouteFrame],
    coordinates: [CLLocationCoordinate2D],
    startLabel: String,
    finishLabel: String,
    outputURL: URL,
    snapshot: any VideoMapRendering,
    configuration: VideoExportRenderConfiguration,
    progressHandler: @escaping @MainActor @Sendable (Double) -> Void
  ) async throws {
    let writerContext = try makeWriter(outputURL: outputURL, size: configuration.size)
    let writer = writerContext.writer
    let receiver = writerContext.receiver
    do {
      try writer.start()
    } catch {
      throw ExportError.videoEncodingFailure
    }
    writer.startSession(atSourceTime: .zero)

    var lastReportedPercentage = 0
    do {
      for (index, frame) in frames.enumerated() {
        try Task.checkCancellation()
        try await append(
          snapshot: snapshot,
          frame: frame,
          at: index,
          coordinates: coordinates,
          startLabel: startLabel,
          finishLabel: finishLabel,
          isFinalFrame: VideoRouteMarkerVisibility.showsFinish(
            frameIndex: index,
            frameCount: frames.count
          ),
          configuration: configuration,
          writerContext: writerContext
        )
        let completedFrameCount = index + 1
        let percentage = VideoExportProgress.percentage(
          completedFrameCount: completedFrameCount,
          totalFrameCount: frames.count
        )
        if percentage > lastReportedPercentage {
          lastReportedPercentage = percentage
          await progressHandler(Double(completedFrameCount) / Double(frames.count))
        }
      }
    } catch {
      writer.cancelWriting()
      throw error
    }

    receiver.finish()
    await writer.finishWriting()
    guard writer.status == .completed else { throw ExportError.videoEncodingFailure }
  }

  private func waitForForeground() async throws {
    guard !VideoExportForegroundPolicy.canRender(applicationState: UIApplication.shared.applicationState) else {
      return
    }
    Log.ui.info("MP4 export paused while the app is not active")
    for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) {
      try Task.checkCancellation()
      guard VideoExportForegroundPolicy.canRender(applicationState: UIApplication.shared.applicationState) else {
        continue
      }
      Log.ui.info("MP4 export resumed in the foreground")
      return
    }
    throw CancellationError()
  }

  private nonisolated func makeWriter(outputURL: URL, size: CGSize) throws -> VideoWriterContext {
    let writer: AVAssetWriter
    do {
      writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
    } catch {
      throw ExportError.videoPreparationFailure
    }
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings(for: size))
    let rawAttributes: [String: any Sendable] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: Int(size.width),
      kCVPixelBufferHeightKey as String: Int(size.height)
    ]
    let pixelBufferAttributes = CVPixelBufferAttributes(rawAttributes: rawAttributes)
    guard let creationAttributes = CVPixelBufferCreationAttributes(pixelBufferAttributes) else {
      throw ExportError.videoPreparationFailure
    }
    let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: creationAttributes)
    return VideoWriterContext(writer: writer, receiver: receiver)
  }

  private nonisolated func append(
    snapshot: any VideoMapRendering,
    frame: CinematicRouteFrame,
    at index: Int,
    coordinates: [CLLocationCoordinate2D],
    startLabel: String,
    finishLabel: String,
    isFinalFrame: Bool,
    configuration: VideoExportRenderConfiguration,
    writerContext: VideoWriterContext
  ) async throws {
    guard let pool = writerContext.receiver.pixelBufferPool else {
      writerContext.writer.cancelWriting()
      throw ExportError.videoEncodingFailure
    }
    do {
      let buffer = try pool.makeMutablePixelBuffer()
      try VideoPixelBufferRenderer.draw(snapshot.image, into: buffer) {
        drawRoute(in: snapshot, coordinates: coordinates, frame: frame, driveWidth: configuration.driveWidth)
        VideoVehicleMarkerRenderer.draw(at: snapshot.point(for: frame.coordinate))
        drawRouteMarkers(
          in: snapshot,
          coordinates: coordinates,
          startLabel: startLabel,
          finishLabel: finishLabel,
          startSystemName: configuration.startSystemName,
          finishSystemName: configuration.finishSystemName,
          showsFinish: isFinalFrame
        )
      }
      let time = CMTime(value: CMTimeValue(index), timescale: CMTimeScale(configuration.framesPerSecond))
      try await writerContext.receiver.append(CVReadOnlyPixelBuffer(buffer), with: time)
    } catch {
      writerContext.writer.cancelWriting()
      throw ExportError.videoEncodingFailure
    }
  }

  private nonisolated func videoSettings(for size: CGSize) -> [String: Any] {
    [
      AVVideoCodecKey: AVVideoCodecType.hevc,
      AVVideoWidthKey: Int(size.width),
      AVVideoHeightKey: Int(size.height),
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: Int(size.width * size.height * 5),
        AVVideoExpectedSourceFrameRateKey: VideoExportLayout.framesPerSecond
      ]
    ]
  }

  private func snapshot(
    for coordinates: [CLLocationCoordinate2D],
    configuration: VideoExportRenderConfiguration
  ) async throws -> VideoMapSnapshot {
    let options = MKMapSnapshotter.Options()
    options.size = configuration.size
    options.scale = 1
    options.region = .fitting(
      coordinates,
      aspectRatio: configuration.size.width / configuration.size.height
    )
    options.pointOfInterestFilter = .excludingAll
    if configuration.alwaysUseLightMapAppearance {
      options.traitCollection = UITraitCollection(userInterfaceStyle: .light)
    }

    for attempt in 0..<snapshotRetryPolicy.maximumAttempts {
      try Task.checkCancellation()
      let snapshotter = MKMapSnapshotter(options: options)
      defer { snapshotter.cancel() }
      do {
        return VideoMapSnapshot(value: try await snapshotter.start())
      } catch is CancellationError {
        throw CancellationError()
      } catch {
        try Task.checkCancellation()
        guard snapshotRetryPolicy.shouldRetry(error),
              let delay = snapshotRetryPolicy.delay(
                afterFailedAttempt: attempt,
                jitter: Double.random(in: -1...1)
              ) else {
          Log.ui.error("Failed to render video map frame: \(error.localizedDescription)")
          throw ExportError.videoPreparationFailure
        }
        Log.ui.info("Retrying a transient video map frame failure: \(error.localizedDescription)")
        try await Task.sleep(for: delay)
      }
    }
    throw ExportError.videoPreparationFailure
  }

  private nonisolated func drawRouteMarkers(
    in snapshot: any VideoMapRendering,
    coordinates: [CLLocationCoordinate2D],
    startLabel: String,
    finishLabel: String,
    startSystemName: String,
    finishSystemName: String,
    showsFinish: Bool
  ) {
    let markerRenderer = MarkerRenderer()
    if let startCoordinate = coordinates.first {
      markerRenderer.draw(
        at: snapshot.point(for: startCoordinate),
        color: .systemGreen,
        systemName: startSystemName,
        label: startLabel
      )
    }
    if showsFinish, let finishCoordinate = coordinates.last {
      markerRenderer.draw(
        at: snapshot.point(for: finishCoordinate),
        color: .systemBlue,
        systemName: finishSystemName,
        label: finishLabel
      )
    }
  }

  private nonisolated func drawRoute(
    in snapshot: any VideoMapRendering,
    coordinates: [CLLocationCoordinate2D],
    frame: CinematicRouteFrame,
    driveWidth: CGFloat
  ) {
    guard !coordinates.isEmpty else { return }
    let routeCoordinates = VideoRouteCoordinateSequence(
      coordinates: coordinates,
      completedSampleIndex: frame.completedSampleIndex,
      endpoint: frame.coordinate
    )
    let visibleBounds = CGRect(origin: .zero, size: snapshot.image.size).insetBy(dx: -20, dy: -20)
    let path = VideoRoutePathBuilder.visiblePath(
      points: routeCoordinates.lazy.map(snapshot.point(for:)),
      within: visibleBounds
    )

    UIColor.systemBlue.setStroke()
    path.lineWidth = driveWidth
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.stroke()
  }

}

nonisolated enum VideoExportLayout {
  static let size = CGSize(width: 1_920, height: 1_080)
  static let framesPerSecond = 24
}

nonisolated enum VideoExportProgress {
  static func percentage(completedFrameCount: Int, totalFrameCount: Int) -> Int {
    guard totalFrameCount > 0 else { return 0 }
    let boundedCompletedCount = min(max(completedFrameCount, 0), totalFrameCount)
    return Int((Double(boundedCompletedCount) / Double(totalFrameCount) * 100).rounded(.down))
  }
}

nonisolated enum VideoRouteMarkerVisibility {
  static func showsFinish(frameIndex: Int, frameCount: Int) -> Bool {
    frameCount > 0 && frameIndex == frameCount - 1
  }
}

nonisolated struct VideoExportRenderConfiguration: Sendable {
  let size: CGSize
  let driveWidth: CGFloat
  let alwaysUseLightMapAppearance: Bool
  let framesPerSecond: Int
  let startSystemName: String
  let finishSystemName: String
}

enum VideoExportForegroundPolicy {
  static func canRender(applicationState: UIApplication.State) -> Bool {
    applicationState == .active
  }
}

private nonisolated struct VideoWriterContext {
  let writer: AVAssetWriter
  let receiver: AVAssetWriterInput.PixelBufferReceiver
}

nonisolated protocol VideoMapRendering: Sendable {
  var image: UIImage { get }
  func point(for coordinate: CLLocationCoordinate2D) -> CGPoint
}

private nonisolated struct VideoMapSnapshot: VideoMapRendering, @unchecked Sendable {
  let value: MKMapSnapshotter.Snapshot
  var image: UIImage { value.image }

  func point(for coordinate: CLLocationCoordinate2D) -> CGPoint {
    value.point(for: coordinate)
  }
}

nonisolated struct VideoSnapshotRetryPolicy {
  let maximumAttempts = 4
  private let baseDelayMilliseconds = [500, 1_500, 4_000]
  private let maximumJitterFraction = 0.2

  func delay(afterFailedAttempt attempt: Int, jitter: Double) -> Duration? {
    guard baseDelayMilliseconds.indices.contains(attempt) else { return nil }
    let boundedJitter = Swift.min(Swift.max(jitter, -1), 1)
    let multiplier = 1 + boundedJitter * maximumJitterFraction
    return .milliseconds(Int(Double(baseDelayMilliseconds[attempt]) * multiplier))
  }

  func shouldRetry(_ error: any Error) -> Bool {
    let error = error as NSError
    if isTransient(error) { return true }
    guard let underlyingError = error.userInfo[NSUnderlyingErrorKey] as? NSError else { return false }
    return isTransient(underlyingError)
  }

  private func isTransient(_ error: NSError) -> Bool {
    if error.domain == MKErrorDomain {
      return [
        Int(MKError.Code.loadingThrottled.rawValue),
        Int(MKError.Code.serverFailure.rawValue),
        Int(MKError.Code.unknown.rawValue)
      ].contains(error.code)
    }
    if error.domain == NSURLErrorDomain {
      return [
        NSURLErrorTimedOut,
        NSURLErrorCannotFindHost,
        NSURLErrorCannotConnectToHost,
        NSURLErrorNetworkConnectionLost,
        NSURLErrorDNSLookupFailed,
        NSURLErrorNotConnectedToInternet,
        NSURLErrorResourceUnavailable,
        NSURLErrorCannotLoadFromNetwork,
        NSURLErrorBadServerResponse,
        NSURLErrorDataNotAllowed,
        NSURLErrorInternationalRoamingOff,
        NSURLErrorCallIsActive
      ].contains(error.code)
    }
    return error.domain == "kCFErrorDomainCFNetwork"
      || error.domain.hasPrefix("com.apple.maps.snapshot")
  }
}

nonisolated enum VideoRoutePathBuilder {

  static func visiblePath<Points: Sequence>(points: Points, within bounds: CGRect) -> UIBezierPath
  where Points.Element == CGPoint {
    let path = UIBezierPath()
    var hasVisiblePoint = false

    for point in points {
      guard point.x.isFinite, point.y.isFinite, bounds.contains(point) else {
        hasVisiblePoint = false
        continue
      }
      if hasVisiblePoint {
        path.addLine(to: point)
      } else {
        path.move(to: point)
        hasVisiblePoint = true
      }
    }
    return path
  }

  static func visibleSegments(points: [CGPoint], within bounds: CGRect) -> [[CGPoint]] {
    var segments: [[CGPoint]] = []
    var currentSegment: [CGPoint] = []

    for point in points {
      guard point.x.isFinite, point.y.isFinite, bounds.contains(point) else {
        if currentSegment.count > 1 {
          segments.append(currentSegment)
        }
        currentSegment = []
        continue
      }
      currentSegment.append(point)
    }

    if currentSegment.count > 1 {
      segments.append(currentSegment)
    }
    return segments
  }
}

nonisolated struct VideoRouteCoordinateSequence: Sequence {
  let coordinates: [CLLocationCoordinate2D]
  let completedSampleIndex: Int
  let endpoint: CLLocationCoordinate2D

  func makeIterator() -> Iterator {
    let lastCompletedIndex = coordinates.isEmpty
      ? -1
      : Swift.min(Swift.max(completedSampleIndex, 0), coordinates.count - 1)
    return Iterator(
      coordinates: coordinates,
      lastCompletedIndex: lastCompletedIndex,
      endpoint: endpoint
    )
  }

  struct Iterator: IteratorProtocol {
    let coordinates: [CLLocationCoordinate2D]
    let lastCompletedIndex: Int
    let endpoint: CLLocationCoordinate2D
    var index = 0
    var emittedEndpoint = false

    mutating func next() -> CLLocationCoordinate2D? {
      if index <= lastCompletedIndex {
        defer { index += 1 }
        return coordinates[index]
      }
      guard !emittedEndpoint else { return nil }
      emittedEndpoint = true
      return endpoint
    }
  }
}

nonisolated enum VideoVehicleMarkerRenderer {

  static let radius: CGFloat = 10

  static func markerRect(centeredAt point: CGPoint) -> CGRect {
    CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
  }

  static func draw(at point: CGPoint) {
    let path = UIBezierPath(ovalIn: markerRect(centeredAt: point))
    UIColor.systemBlue.setFill()
    path.fill()
    UIColor.white.setStroke()
    path.lineWidth = 3
    path.stroke()
  }
}

nonisolated enum VideoPixelBufferRenderer {

  static let bitmapInfo: CGBitmapInfo = [
    .byteOrder32Little,
    CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)
  ]

  static func draw(
    _ image: UIImage,
    into mutableBuffer: borrowing CVMutablePixelBuffer,
    overlay: () -> Void = { }
  ) throws {
    try autoreleasepool {
      guard let cgImage = image.cgImage else { throw ExportError.videoEncodingFailure }
      try mutableBuffer.withUnsafeBuffer { buffer in
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
          data: CVPixelBufferGetBaseAddress(buffer),
          width: CVPixelBufferGetWidth(buffer),
          height: CVPixelBufferGetHeight(buffer),
          bitsPerComponent: 8,
          bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: bitmapInfo.rawValue
        ) else { throw ExportError.videoEncodingFailure }
        context.draw(
          cgImage,
          in: CGRect(
            x: 0,
            y: 0,
            width: CVPixelBufferGetWidth(buffer),
            height: CVPixelBufferGetHeight(buffer)
          )
        )
        context.saveGState()
        context.translateBy(x: 0, y: CGFloat(CVPixelBufferGetHeight(buffer)))
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        overlay()
        UIGraphicsPopContext()
        context.restoreGState()
      }
    }
  }
}
