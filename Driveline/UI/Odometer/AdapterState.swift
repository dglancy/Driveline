//
//  AdapterState.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

import CoreBluetooth
import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class AdapterState: NSObject, OdometerReadingService {
  private let preferences: UserPreferences
  private(set) var savedAdapter: Device?
  private(set) var isSampling = false
  private var pendingReconnect: Device?
  @ObservationIgnored private var fuelSampleID: UUID?
  @ObservationIgnored private var endpointSampleID: UUID?
  @ObservationIgnored private var endpointBackgroundTask = UIBackgroundTaskIdentifier.invalid

  var hasSavedAdapter: Bool { savedAdapter != nil }
  var savedAdapterID: UUID? { savedAdapter?.id }

  init(preferences: UserPreferences = UserPreferences()) {
    self.preferences = preferences
    self.savedAdapter = preferences.odometerAdapter
    super.init()
  }

  enum Phase {
    case disconnected, connecting, discovering, initializing, ready, reading, disconnecting, failed
  }

  struct Device: Identifiable {
    let id: UUID
    let name: String
    var isPreferred: Bool { name.caseInsensitiveCompare("vLinker MC-IOS") == .orderedSame }
  }

  enum Reading {
    case idle, checking, ecuFailure(ELMReply), odometerFailure(ELMReply), transportFailure(ecuResponded: Bool)
    case kilometres(Double)
  }

  private(set) var phase: Phase = .disconnected
  private(set) var reading: Reading = .idle
  private(set) var bluetooth: CBManagerState = .unknown
  private(set) var authorization = CBCentralManager.authorization
  private(set) var scanning = false
  private(set) var devices: [Device] = []
  private(set) var profile: String?
  private(set) var log = ""
  var selection: UUID?

  private var central: CBCentralManager?
  private var discovered: [UUID: CBPeripheral] = [:]
  private var peripheral: CBPeripheral?
  private var rx: CBCharacteristic?
  private var tx: CBCharacteristic?
  private var remainingServices = 0
  private var discoveryFailed = false
  private var disconnectOutcome: Phase = .disconnected
  private var scanRequested = false
  private var scanTimeout: Task<Void, Never>?
  private var timeout: Task<Void, Never>?
  private var operation: Task<Void, Never>?
  private var pending: CheckedContinuation<String, any Error>?
  private var waitingForWrite: Data?
  private var buffer = ELMPromptBuffer()
  private var ecuResponded = false

  var canConnect: Bool {
    bluetooth == .poweredOn && selection != nil && peripheral == nil && operation == nil
  }

  var canScan: Bool {
    peripheral == nil && !scanning && (bluetooth == .poweredOn || central == nil)
  }

  var canDisconnect: Bool { peripheral != nil && phase != .disconnecting }

  func scan() {
    guard canScan else { return }
    scanRequested = true
    if central == nil {
      central = CBCentralManager(delegate: self, queue: nil)
    } else {
      startScan()
    }
  }

  private func startScan() {
    guard scanRequested, let central, central.state == .poweredOn else { return }
    scanRequested = false
    discovered.removeAll()
    devices.removeAll()
    selection = nil
    scanning = true
    record("BLE scan started")
    central.scanForPeripherals(withServices: nil)
    scanTimeout = Task { [weak self] in
      try? await Task.sleep(for: .seconds(15))
      guard !Task.isCancelled else { return }
      self?.stopScan()
    }
  }

  private func stopScan() {
    scanRequested = false
    scanTimeout?.cancel()
    guard scanning else { return }
    central?.stopScan()
    scanning = false
    record("BLE scan stopped")
  }

  func connect() {
    guard canConnect, let selection, let device = discovered[selection] else { return }
    connect(device, name: devices.first { $0.id == selection }?.name ?? selection.uuidString)
  }

  private func connect(_ device: CBPeripheral, name: String) {
    stopScan()
    pendingReconnect = nil
    profile = nil
    reading = .idle
    ecuResponded = false
    discoveryFailed = false
    peripheral = device
    phase = .connecting
    record("BLE connecting to \(name)")
    central?.connect(device)
    armTimeout(seconds: 20, context: "BLE connection/GATT")
  }

  func reconnectSavedAdapter() {
    guard let savedAdapter, peripheral == nil, !scanning, pendingReconnect == nil else { return }
    pendingReconnect = savedAdapter
    phase = .disconnected
    if central == nil {
      central = CBCentralManager(delegate: self, queue: nil)
    } else {
      reconnectIfReady()
    }
  }

  private func reconnectIfReady() {
    guard let central, central.state == .poweredOn, let saved = pendingReconnect else { return }
    if let device = central.retrievePeripherals(withIdentifiers: [saved.id]).first {
      connect(device, name: saved.name)
    } else {
      scanning = true
      central.scanForPeripherals(withServices: [CBUUID(string: "18F0")])
      scanTimeout = Task { [weak self] in
        try? await Task.sleep(for: .seconds(8))
        guard !Task.isCancelled else { return }
        self?.disconnect()
      }
    }
  }

  func forgetAdapter() {
    guard !isSampling else { return }
    disconnect()
    savedAdapter = nil
    preferences.setOdometerAdapter(nil)
  }

  func disconnect() {
    pendingReconnect = nil
    stopScan()
    guard canDisconnect else { return }
    if phase == .reading { reading = .idle }
    close(outcome: .disconnected)
  }

  private func close(outcome: Phase) {
    guard let peripheral, phase != .disconnecting else { return }
    record("BLE disconnect requested")
    phase = .disconnecting
    disconnectOutcome = outcome
    finishCommand(.failure(SessionError.interrupted))
    central?.cancelPeripheralConnection(peripheral)
  }

  private func resetConnection(to phase: Phase) {
    finishCommand(.failure(SessionError.interrupted))
    peripheral?.delegate = nil
    peripheral = nil
    rx = nil
    tx = nil
    self.phase = phase
  }

  private func fail(_ detail: String) {
    record("ERROR \(detail)")
    if phase == .reading {
      reading = .transportFailure(ecuResponded: ecuResponded)
    }
    if !buffer.partial.isEmpty { record("RX partial \(String(reflecting: buffer.partial))") }
    close(outcome: .failed)
  }

  private func armTimeout(seconds: Int, context: String) {
    timeout?.cancel()
    timeout = Task { [weak self] in
      try? await Task.sleep(for: .seconds(seconds))
      guard !Task.isCancelled else { return }
      self?.fail("\(context) timed out")
    }
  }

  private enum SessionError: Error { case interrupted }

  private func send(_ command: String) async throws -> String {
    guard let peripheral, let tx, pending == nil,
          phase == .initializing || phase == .reading || (isSampling && phase == .ready) else {
      throw SessionError.interrupted
    }
    return try await withCheckedThrowingContinuation { continuation in
      pending = continuation
      buffer = ELMPromptBuffer()
      record("TX \(command)")
      armTimeout(seconds: isSampling ? 5 : 12, context: command)
      let data = Data((command + "\r").utf8)
      if !tx.properties.contains(.writeWithoutResponse) {
        peripheral.writeValue(data, for: tx, type: .withResponse)
      } else if peripheral.canSendWriteWithoutResponse {
        peripheral.writeValue(data, for: tx, type: .withoutResponse)
      } else {
        waitingForWrite = data
      }
    }
  }

  private func finishCommand(_ result: Result<String, any Error>) {
    timeout?.cancel()
    waitingForWrite = nil
    let continuation = pending
    pending = nil
    buffer = ELMPromptBuffer()
    continuation?.resume(with: result)
  }

  private func initializeAdapter() {
    phase = .initializing
    operation = Task {
      defer { operation = nil }
      do {
        for command in ["ATE0", "ATH0", "ATSP0"] {
          let reply = try await send(command)
          guard reply.split(whereSeparator: { $0.isNewline || $0 == ">" }).contains(where: {
            $0.trimmingCharacters(in: .whitespaces).uppercased() == "OK"
          }) else {
            fail("\(command) was not acknowledged")
            return
          }
        }
        if phase == .initializing, let peripheral {
          if !isSampling {
            let device = Device(
              id: peripheral.identifier,
              name: devices.first { $0.id == peripheral.identifier }?.name
                ?? savedAdapter?.name ?? peripheral.name ?? String(localized: "Unnamed device")
            )
            savedAdapter = device
            preferences.setOdometerAdapter(device)
          }
          phase = .ready
        }
      } catch {
        if phase == .initializing { fail("Adapter initialization interrupted") }
      }
    }
  }

  func readOdometer() {
    guard !isSampling, phase == .ready, operation == nil else { return }
    phase = .reading
    reading = .checking
    ecuResponded = false
    operation = Task {
      defer { operation = nil }
      do {
        let speed = ELMReply.decode(try await send(ELMReply.PID.speed.command), pid: .speed)
        guard phase == .reading else { return }
        record("ECU 010D \(speed)")
        guard case .value = speed else {
          reading = .ecuFailure(speed)
          phase = .ready
          return
        }
        ecuResponded = true
        let result = ELMReply.decode(try await send(ELMReply.PID.odometer.command), pid: .odometer)
        guard phase == .reading else { return }
        record("ECU 01A6 \(result)")
        if case .value(let tenths) = result {
          reading = .kilometres(Double(tenths) / 10)
        } else {
          reading = .odometerFailure(result)
        }
        phase = .ready
      } catch {
        if phase == .reading { fail("Read interrupted") }
      }
    }
  }

  private func record(_ line: String) {
    log += line + "\n"
  }
}

// MARK: - Automatic endpoint reads

extension AdapterState {
  func sampleOdometerMetres(at endpoint: OdometerEndpoint) async -> Double? {
    if endpoint == .fuelStop, peripheral != nil || scanning || pendingReconnect != nil { return nil }
    if endpoint != .fuelStop, let fuelSampleID {
      stopEndpointSample(fuelSampleID)
      while self.fuelSampleID == fuelSampleID, !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(50))
      }
    }
    guard !Task.isCancelled, !isSampling, let savedAdapter,
          CBCentralManager.authorization == .allowedAlways else { return nil }
    let sampleID = UUID()
    endpointSampleID = sampleID
    if endpoint == .fuelStop { fuelSampleID = sampleID }
    isSampling = true
    endpointBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Read route odometer") { [weak self] in
      self?.stopEndpointSample(sampleID, reason: "Background time expired")
    }
    let arrivalDeadline = endpoint != .departure ? ContinuousClock.now + OdometerEndpointRetry.arrivalTimeLimit : nil
    let arrivalTimeout = arrivalDeadline.map { startArrivalTimeout(until: $0, sampleID: sampleID) }
    defer {
      arrivalTimeout?.cancel()
      stopEndpointSample(sampleID)
      fuelSampleID = nil
      isSampling = false
    }

    if peripheral?.identifier != savedAdapter.id { disconnect() }
    let maximumAttempts = OdometerEndpointRetry.maximumAttempts(at: endpoint)
    return await withTaskCancellationHandler {
      await OdometerEndpointRetry.sample(
        at: endpoint,
        isConnected: { self.isReady(for: savedAdapter.id) },
        connect: { attempt in
          await self.connectForEndpoint(
            savedAdapter.id, sampleID: sampleID, attempt: attempt, maximumAttempts: maximumAttempts, arrivalDeadline: arrivalDeadline
          )
        },
        read: { await self.readEndpoint(attempt: $0, maximumAttempts: maximumAttempts) },
        canContinue: {
          self.canSampleEndpoint(sampleID) && (arrivalDeadline.map { ContinuousClock.now < $0 } ?? true)
        }
      )
    } onCancel: { [weak self] in
      Task { @MainActor in
        self?.stopEndpointSample(sampleID, reason: "Cancelled")
      }
    }
  }

  private func startArrivalTimeout(until deadline: ContinuousClock.Instant, sampleID: UUID) -> Task<Void, Never> {
    Task { [weak self] in
      try? await Task.sleep(until: deadline, clock: .continuous)
      guard !Task.isCancelled else { return }
      self?.stopEndpointSample(sampleID, reason: "Arrival time limit reached")
    }
  }

  private func canSampleEndpoint(_ sampleID: UUID) -> Bool {
    guard endpointSampleID == sampleID, CBCentralManager.authorization == .allowedAlways else { return false }
    return bluetooth != .poweredOff && bluetooth != .unauthorized && bluetooth != .unsupported
  }

  private func isReady(for adapterID: UUID) -> Bool {
    phase == .ready && peripheral?.identifier == adapterID && operation == nil
  }

  private func connectForEndpoint(
    _ adapterID: UUID,
    sampleID: UUID,
    attempt: Int,
    maximumAttempts: Int,
    arrivalDeadline: ContinuousClock.Instant?
  ) async -> Bool {
    record("Endpoint BLE attempt \(attempt)/\(maximumAttempts)")
    let deadline = arrivalDeadline ?? (ContinuousClock.now + .seconds(attempt == 1 ? 10 : 5))
    var requestedConnection = pendingReconnect != nil || (peripheral?.identifier == adapterID && phase != .disconnecting)

    while ContinuousClock.now < deadline, !Task.isCancelled, canSampleEndpoint(sampleID) {
      if isReady(for: adapterID) { return true }
      if requestedConnection && phase == .failed { break }
      if !requestedConnection, peripheral == nil, !scanning {
        reconnectSavedAdapter()
        requestedConnection = true
      }
      try? await Task.sleep(for: .milliseconds(100))
    }

    record("Endpoint BLE attempt \(attempt) did not connect")
    disconnect()
    return false
  }

  private func readEndpoint(attempt: Int, maximumAttempts: Int) async -> Double? {
    record("Endpoint odometer attempt \(attempt)/\(maximumAttempts)")
    do {
      let raw = try await send(ELMReply.PID.odometer.command)
      let reply = ELMReply.decode(raw, pid: .odometer)
      record("Endpoint ECU 01A6 \(reply)")
      if case .value(let tenths) = reply { return Double(tenths) * 100 }
    } catch {
      record("Endpoint odometer attempt \(attempt) interrupted")
    }
    return nil
  }

  private func stopEndpointSample(_ sampleID: UUID, reason: String? = nil) {
    guard endpointSampleID == sampleID else { return }
    endpointSampleID = nil
    if let reason { record("Endpoint odometer stopped: \(reason)") }
    disconnect()
    if endpointBackgroundTask != .invalid {
      UIApplication.shared.endBackgroundTask(endpointBackgroundTask)
      endpointBackgroundTask = .invalid
    }
  }
}

extension AdapterState: @preconcurrency CBCentralManagerDelegate {
  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    bluetooth = central.state
    authorization = CBCentralManager.authorization
    record("Bluetooth state=\(bluetooth.rawValue) authorization=\(authorization.rawValue)")
    if bluetooth == .poweredOn {
      startScan()
      reconnectIfReady()
    } else if bluetooth != .unknown && bluetooth != .resetting {
      stopScan()
    }
    if bluetooth != .poweredOn, peripheral != nil {
      if phase == .reading { reading = .transportFailure(ecuResponded: ecuResponded) }
      resetConnection(to: .failed)
    }
  }

  func centralManager(
    _ central: CBCentralManager,
    didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any],
    rssi RSSI: NSNumber
  ) {
    if let saved = pendingReconnect {
      if saved.id == peripheral.identifier { connect(peripheral, name: saved.name) }
      return
    }
    guard scanning, discovered[peripheral.identifier] == nil else { return }
    let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String
      ?? peripheral.name ?? String(localized: "Unnamed device")
    let device = Device(id: peripheral.identifier, name: name)
    discovered[device.id] = peripheral
    if device.isPreferred {
      devices.insert(device, at: 0)
      if selection == nil { selection = device.id }
    } else {
      devices.append(device)
    }
    record("BLE discovered \(name) [\(device.id)]")
  }

  func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    guard self.peripheral === peripheral, phase == .connecting else { return }
    phase = .discovering
    record("BLE connected")
    peripheral.delegate = self
    peripheral.discoverServices(nil)
  }

  func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?) {
    guard self.peripheral === peripheral else { return }
    record("BLE connection failed \(error?.localizedDescription ?? "")")
    resetConnection(to: phase == .disconnecting ? disconnectOutcome : .failed)
  }

  func centralManager(
    _ central: CBCentralManager,
    didDisconnectPeripheral peripheral: CBPeripheral,
    error: (any Error)?
  ) {
    guard self.peripheral === peripheral else { return }
    record("BLE disconnected \(error?.localizedDescription ?? "")")
    if !buffer.partial.isEmpty { record("RX partial \(String(reflecting: buffer.partial))") }
    if phase == .reading { reading = .transportFailure(ecuResponded: ecuResponded) }
    resetConnection(to: phase == .disconnecting ? disconnectOutcome : .failed)
  }
}

extension AdapterState: @preconcurrency CBPeripheralDelegate {
  func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
    guard self.peripheral === peripheral, phase == .discovering else { return }
    guard error == nil, let services = peripheral.services, !services.isEmpty else {
      fail("GATT service discovery: \(error?.localizedDescription ?? "no services")")
      return
    }
    remainingServices = services.count
    for service in services {
      record("GATT service \(service.uuid)")
      peripheral.discoverCharacteristics(nil, for: service)
    }
  }

  func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
    guard self.peripheral === peripheral, phase == .discovering else { return }
    if let error {
      record("GATT \(service.uuid) discovery failed: \(error.localizedDescription)")
      if service.uuid == CBUUID(string: "18F0") { discoveryFailed = true }
    }
    for characteristic in service.characteristics ?? [] {
      let properties = characteristic.properties
      let flags: [(CBCharacteristicProperties, String)] = [
        (.read, "read"), (.write, "write"), (.writeWithoutResponse, "writeWithoutResponse"),
        (.notify, "notify"), (.indicate, "indicate"), (.broadcast, "broadcast"),
        (.authenticatedSignedWrites, "signedWrite"), (.extendedProperties, "extended"),
        (.notifyEncryptionRequired, "encryptedNotify"), (.indicateEncryptionRequired, "encryptedIndicate")
      ]
      let names = flags.filter { properties.contains($0.0) }.map(\.1).joined(separator: ", ")
      record("GATT \(service.uuid)/\(characteristic.uuid) [\(names)] flags=\(properties.rawValue)")
      guard service.uuid == CBUUID(string: "18F0") else { continue }
      if characteristic.uuid == CBUUID(string: "2AF0"),
         !properties.isDisjoint(with: [.notify, .indicate]) {
        rx = characteristic
      }
      if characteristic.uuid == CBUUID(string: "2AF1"),
         !properties.isDisjoint(with: [.write, .writeWithoutResponse]) {
        tx = characteristic
      }
    }
    remainingServices -= 1
    guard remainingServices == 0 else { return }
    guard !discoveryFailed, let rx, let tx else {
      fail("GATT expected 18F0 with notify 2AF0 and write 2AF1")
      return
    }
    let selectedProfile = "18F0 / RX \(rx.uuid) / TX \(tx.uuid)"
    profile = selectedProfile
    record("GATT selected \(selectedProfile)")
    peripheral.setNotifyValue(true, for: rx)
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateNotificationStateFor characteristic: CBCharacteristic,
    error: (any Error)?
  ) {
    guard self.peripheral === peripheral, characteristic === rx, phase != .disconnecting else { return }
    guard error == nil, characteristic.isNotifying else {
      fail("GATT subscription: \(error?.localizedDescription ?? "notifications disabled")")
      return
    }
    guard phase == .discovering else { return }
    timeout?.cancel()
    record("GATT notifications enabled")
    initializeAdapter()
  }

  func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: (any Error)?) {
    guard self.peripheral === peripheral, characteristic === tx, phase != .disconnecting, let error else { return }
    fail("GATT write: \(error.localizedDescription)")
  }

  func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
    guard self.peripheral === peripheral, let data = waitingForWrite, let tx else { return }
    waitingForWrite = nil
    peripheral.writeValue(data, for: tx, type: .withoutResponse)
  }

  func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?) {
    guard self.peripheral === peripheral, characteristic === rx, phase != .disconnecting else { return }
    guard error == nil, let data = characteristic.value, let fragment = String(data: data, encoding: .ascii) else {
      if let data = characteristic.value { record("RX invalid bytes \(Array(data))") }
      fail("GATT receive: \(error?.localizedDescription ?? "invalid ASCII")")
      return
    }
    record("RX \(String(reflecting: fragment))")
    guard pending != nil, waitingForWrite == nil else { return }
    let replies = buffer.append(fragment)
    if let reply = replies.first {
      record("REPLY \(String(reflecting: reply))")
      finishCommand(.success(reply))
    } else if buffer.partial.utf8.count > 16_384 {
      fail("ELM reply exceeded buffer limit")
    }
  }
}
