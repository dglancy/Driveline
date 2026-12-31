//
//  OdometerEndpointRetryTests.swift
//  Driveline
//
//  Created by Damien Glancy on 31/12/2026.
//

import Testing
@testable import Driveline

@MainActor
struct OdometerEndpointRetryTests {
  @Test
  func arrivalDoesNotRetryConnection() async {
    let adapter = AttemptedAdapter(connections: [false, true], readings: [54_292_400])

    #expect(await adapter.sample(at: .arrival) == nil)
    #expect(adapter.connectionAttempts == [1])
    #expect(adapter.readAttempts.isEmpty)
  }

  @Test
  func arrivalDoesNotRetryReading() async {
    let adapter = AttemptedAdapter(connections: [true], readings: [nil, 54_292_400])

    #expect(await adapter.sample(at: .arrival) == nil)
    #expect(adapter.connectionAttempts == [1])
    #expect(adapter.readAttempts == [1])
  }

  @Test(arguments: [OdometerEndpoint.departure, .arrival, .fuelStop])
  func readsImmediatelyWhenConnectionIsAlreadyReady(endpoint: OdometerEndpoint) async {
    let adapter = AttemptedAdapter(connections: [], readings: [54_292_400], isConnected: true)

    #expect(await adapter.sample(at: endpoint) == 54_292_400)
    #expect(adapter.connectionAttempts.isEmpty)
    #expect(adapter.readAttempts == [1])
  }

  @Test
  func connectionAndReadingMayEachSucceedOnFourthAttempt() async {
    let adapter = AttemptedAdapter(connections: [false, false, false, true], readings: [nil, nil, nil, 54_292_400])

    let metres = await adapter.sample()

    #expect(metres == 54_292_400)
    #expect(adapter.connectionAttempts == [1, 2, 3, 4])
    #expect(adapter.readAttempts == [1, 2, 3, 4])
  }

  @Test
  func exhaustedConnectionAttemptsNeverSendARead() async {
    let adapter = AttemptedAdapter(connections: [false, false, false, false, true], readings: [54_292_400])

    #expect(await adapter.sample() == nil)
    #expect(adapter.connectionAttempts == [1, 2, 3, 4])
    #expect(adapter.readAttempts.isEmpty)
  }

  @Test
  func exhaustedReadAttemptsDoNotSendAFifthRequest() async {
    let adapter = AttemptedAdapter(connections: [true], readings: [nil, nil, nil, nil, 54_292_400])

    #expect(await adapter.sample() == nil)
    #expect(adapter.connectionAttempts == [1])
    #expect(adapter.readAttempts == [1, 2, 3, 4])
  }

  @Test
  func reconnectsIfTransportDropsBetweenReadAttempts() async {
    let adapter = AttemptedAdapter(connections: [true, false, true], readings: [nil, 54_292_400])
    adapter.disconnectAfterReadAttempt = 1

    #expect(await adapter.sample() == 54_292_400)
    #expect(adapter.connectionAttempts == [1, 2, 3])
    #expect(adapter.readAttempts == [1, 2])
  }

  @Test
  func stopsWhenBackgroundTimeExpires() async {
    let adapter = AttemptedAdapter(connections: [true], readings: [nil, 54_292_400])
    adapter.expireAfterReadAttempt = 1

    #expect(await adapter.sample() == nil)
    #expect(adapter.connectionAttempts == [1])
    #expect(adapter.readAttempts == [1])
  }
}

@MainActor
private final class AttemptedAdapter {
  private var connections: [Bool]
  private var readings: [Double?]
  private var isConnected: Bool
  private var canContinue = true
  private(set) var connectionAttempts: [Int] = []
  private(set) var readAttempts: [Int] = []
  var disconnectAfterReadAttempt: Int?
  var expireAfterReadAttempt: Int?

  init(connections: [Bool], readings: [Double?], isConnected: Bool = false) {
    self.connections = connections
    self.readings = readings
    self.isConnected = isConnected
  }

  func sample(at endpoint: OdometerEndpoint = .departure) async -> Double? {
    await OdometerEndpointRetry.sample(
      at: endpoint,
      isConnected: { self.isConnected },
      connect: { attempt in
        self.connectionAttempts.append(attempt)
        self.isConnected = !self.connections.isEmpty && self.connections.removeFirst()
        return self.isConnected
      },
      read: { attempt in
        self.readAttempts.append(attempt)
        if attempt == self.disconnectAfterReadAttempt { self.isConnected = false }
        if attempt == self.expireAfterReadAttempt { self.canContinue = false }
        return self.readings.isEmpty ? nil : self.readings.removeFirst()
      },
      canContinue: { self.canContinue },
      retryDelay: .zero
    )
  }
}
