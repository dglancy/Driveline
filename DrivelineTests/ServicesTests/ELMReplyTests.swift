//
//  ELMReplyTests.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

import Testing
@testable import Driveline

struct ELMReplyTests {
  @Test func fragmentedReply() {
    var buffer = ELMPromptBuffer()
    #expect(buffer.append("SEARCHING...\r41 A").isEmpty)
    #expect(buffer.append("6 00 01 E2").isEmpty)
    #expect(buffer.append(" 40\r").isEmpty)
    let replies = buffer.append(">")
    #expect(replies == ["SEARCHING...\r41 A6 00 01 E2 40\r>"])
    #expect(buffer.partial.isEmpty)
    #expect(ELMReply.decode(replies.joined(), pid: .odometer) == .value(123_456))
  }

  @Test(arguments: ["41 A6 FF FF FF FF\r>", "41A6FFFFFFFF\r41 A6 FF FF FF FF\r>"])
  func unsignedOdometer(reply: String) {
    #expect(ELMReply.decode(reply, pid: .odometer) == .value(UInt32.max))
  }

  @Test func stationarySpeed() {
    #expect(ELMReply.decode("010D\rSEARCHING...41 0D 00\r>", pid: .speed) == .value(0))
  }

  @Test func noData() {
    #expect(ELMReply.decode("SEARCHING...\rNO DATA\r>", pid: .odometer) == .noData)
  }

  @Test(arguments: ["41 A6 00 01 E2", "41 A6 00 01 E2 GG", "41A6+0000001", "41 A6 00 01 E2 40 FF", "41 0D 00", ">", "41 A6 00 00 00 01\r41 A6 00"])
  func malformedReplies(reply: String) {
    #expect(ELMReply.decode(reply, pid: .odometer) == .malformed)
  }

  @Test func conflictingECUs() {
    let reply = "41 A6 00 00 00 01\r41 A6 00 00 00 02\r>"
    #expect(ELMReply.decode(reply, pid: .odometer) == .conflicting)
  }

  @Test func adapterError() {
    #expect(ELMReply.decode("CAN ERROR\r>", pid: .odometer) == .adapterStatus("CANERROR"))
  }
}
