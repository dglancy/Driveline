//
//  AdapterStateTests.swift
//  Driveline
//
//  Created by Damien Glancy on 02/01/2027.
//

@testable import Driveline
import CoreBluetooth
import Foundation
import Testing

@MainActor
struct AdapterStateTests {
  @Test(arguments: [false, true])
  func discoverySelectsMatchingChannelsDespiteUnrelatedErrors(alternate: Bool) throws {
    let service = makeService(receive: alternate ? .indicate : .notify, transmit: alternate ? .writeWithoutResponse : .write)
    var discovery = AdapterDiscovery()
    var log: [String] = []
    discovery.inspect(makeService(id: "180F"), error: CocoaError(.fileReadUnknown)) { log.append($0) }
    #expect(discovery.channels == nil)
    discovery.inspect(service, error: nil) { log.append($0) }
    let channels = try #require(discovery.channels)
    #expect(channels.rx === service.characteristics?.first)
    #expect(channels.tx === service.characteristics?.last)
    #expect(log.contains { $0.contains(alternate ? "[indicate]" : "[notify]") })
    #expect(log.contains { $0.contains(alternate ? "[writeWithoutResponse]" : "[write]") })
  }

  @Test func discoveryRejectsInvalidOrFailedProfiles() {
    for service in [makeService(id: "180F"), makeService(receive: .read), makeService(transmit: .notify)] {
      var discovery = AdapterDiscovery()
      discovery.inspect(service, error: nil) { _ in }
      #expect(discovery.channels == nil)
    }
    var discovery = AdapterDiscovery()
    discovery.inspect(makeService(), error: CocoaError(.fileReadUnknown)) { _ in }
    #expect(discovery.channels == nil)
  }

  private func makeService(
    id: String = "18F0", receive: CBCharacteristicProperties = .notify, transmit: CBCharacteristicProperties = .write
  ) -> CBMutableService {
    let service = CBMutableService(type: CBUUID(string: id), primary: true)
    service.characteristics = [
      CBMutableCharacteristic(type: CBUUID(string: "2AF0"), properties: receive, value: nil, permissions: .readable),
      CBMutableCharacteristic(type: CBUUID(string: "2AF1"), properties: transmit, value: nil, permissions: .writeable)
    ]
    return service
  }

  @Test func forgettingRestoredAdapterClearsPersistentSelection() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = UserPreferences(defaults: defaults)
    let device = AdapterState.Device(id: UUID(), name: "VLINKER mc-ios")
    preferences.setOdometerAdapter(device)
    let state = AdapterState(preferences: preferences)
    #expect(state.savedAdapterID == device.id)
    #expect(state.savedAdapter?.isPreferred == true)
    #expect(!AdapterState.Device(id: device.id, name: "vLinker").isPreferred)
    state.forgetAdapter()
    #expect(!state.hasSavedAdapter)
    #expect(AdapterState(preferences: preferences).savedAdapterID == nil)
  }

  @Test(arguments: [OdometerEndpoint.departure, .arrival, .fuelStop])
  func disconnectedCommandsWithoutSavedDeviceLeaveAdapterIdle(endpoint: OdometerEndpoint) async throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let state = AdapterState(preferences: UserPreferences(defaults: defaults))
    state.selection = UUID()
    state.connect()
    state.reconnectSavedAdapter()
    state.readOdometer()
    let reading = await state.sampleOdometerMetres(at: endpoint)
    #expect(reading == nil)
    #expect(!state.isSampling)
    #expect(state.phase == .disconnected)
    #expect(state.canScan)
    #expect(!state.canConnect)
    #expect(!state.canDisconnect)
    #expect(state.log.isEmpty)
  }
}
