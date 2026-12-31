//
//  ELMReply.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

import Foundation

nonisolated struct ELMPromptBuffer {
  private(set) var partial = ""

  mutating func append(_ fragment: String) -> [String] {
    partial += fragment
    let parts = partial.components(separatedBy: ">")
    partial = parts.last ?? ""
    return parts.dropLast().map { $0 + ">" }
  }
}

nonisolated enum ELMReply: Equatable {
  case value(UInt32)
  case noData
  case adapterStatus(String)
  case malformed
  case conflicting

  enum PID: String {
    case speed = "0D"
    case odometer = "A6"

    var command: String { "01" + rawValue }
    var payloadLength: Int { self == .speed ? 1 : 4 }
  }

  static func decode(_ reply: String, pid: PID) -> Self {
    var values: Set<UInt32> = []
    var statuses: [String] = []
    var malformed = false
    for part in reply.split(whereSeparator: { $0 == ">" || $0.isNewline }) {
      var line = part.trimmingCharacters(in: .whitespaces).uppercased()
      if line.hasPrefix("SEARCHING...") {
        line = String(line.dropFirst("SEARCHING...".count))
      }
      let compact = line.filter { !$0.isWhitespace }
      if compact.isEmpty || compact == pid.command { continue }
      if ["NODATA", "UNABLETOCONNECT", "BUSINIT:ERROR", "BUSERROR", "CANERROR",
          "STOPPED", "BUFFERFULL", "DATAERROR", "FBERROR", "LVRESET", "?"].contains(compact) {
        statuses.append(compact)
        continue
      }
      let prefix = "41" + pid.rawValue
      guard compact.hasPrefix(prefix),
            compact.count == prefix.count + pid.payloadLength * 2,
            let value = UInt32(compact.dropFirst(prefix.count), radix: 16),
            compact.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) }) else {
        malformed = true
        continue
      }
      values.insert(value)
    }

    if values.count > 1 { return .conflicting }
    if malformed { return .malformed }
    if statuses.contains(where: { $0 != "NODATA" }) {
      return .adapterStatus(statuses.filter { $0 != "NODATA" }.joined(separator: ", "))
    }
    if let value = values.first { return .value(value) }
    return statuses.isEmpty ? .malformed : .noData
  }
}
