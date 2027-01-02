//
//  ExportRouteVideoTests.swift
//  Driveline
//
//  Created by Damien Glancy on 02/01/2027.
//

@testable import Driveline
import AVFoundation
import CoreLocation
import Testing
import UIKit

@MainActor
struct ExportRouteVideoTests {
  @Test func emptyRouteDoesNotBeginEncoding() async {
    var progress: [Double] = []
    let exporter = ExportRouteVideo { progress.append($0) }
    await #expect(throws: ExportError.emptyDrive) {
      try await exporter.export(route: Route(name: "Empty"))
    }
    #expect(progress.isEmpty)
  }

  @Test func writesPlayableMovieAndReportsEachCompletedFrame() async throws {
    let output = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".mp4")
    defer { try? FileManager.default.removeItem(at: output) }
    let size = CGSize(width: 640, height: 360)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }
    let coordinates = [CLLocationCoordinate2D(latitude: 53, longitude: -6),
                       CLLocationCoordinate2D(latitude: 54, longitude: -5)]
    let frames = coordinates.enumerated().map { index, coordinate in
      CinematicRouteFrame(coordinate: coordinate, cameraCenter: coordinate, heading: 0, completedSampleIndex: index)
    }
    let configuration = VideoExportRenderConfiguration(
      size: size, driveWidth: 5, alwaysUseLightMapAppearance: true, framesPerSecond: 24,
      startSystemName: "circle.fill", finishSystemName: "flag.fill"
    )
    var progress: [Double] = []
    try await ExportRouteVideo().encodeFrames(
      frames, coordinates: coordinates, startLabel: "Start", finishLabel: "Finish",
      outputURL: output, snapshot: TestMap(image: image), configuration: configuration
    ) { progress.append($0) }

    #expect(progress == [0.5, 1])
    let movie = AVURLAsset(url: output)
    let tracks = try await movie.loadTracks(withMediaType: .video)
    #expect(tracks.count == 1)
    let track = try #require(tracks.first)
    let dimensions = try await track.load(.naturalSize)
    #expect(dimensions == size)
    let duration = try await movie.load(.duration)
    #expect(abs(duration.seconds - 2.0 / 24) < 0.001)
  }
}

private nonisolated struct TestMap: VideoMapRendering {
  let image: UIImage

  func point(for coordinate: CLLocationCoordinate2D) -> CGPoint {
    CGPoint(x: 120 + (coordinate.longitude + 6) * 400, y: 240 - (coordinate.latitude - 53) * 120)
  }
}
