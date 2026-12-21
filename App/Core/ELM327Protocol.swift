// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// Parser for ELM327 replies. Pure functions, no I/O, so the same code serves real adapters, Demo Mode and the tests.

import Foundation

enum ELM327 {
    /// Reset, echo off, linefeeds off, spaces off, headers off, automatic protocol.
    static let initSequence = ["ATZ", "ATE0", "ATL0", "ATS0", "ATH0", "ATSP0"]

    enum ReplyError: Error, Equatable, Sendable {
        case noData
        case unableToConnect
        case unknownCommand
        case stopped
        case busError(String)
        case malformed(String)
        case timeout

        var message: String {
            switch self {
            case .noData: "The car did not answer this request (NO DATA)."
            case .unableToConnect: "The adapter could not talk to the car. Is the ignition on?"
            case .unknownCommand: "The adapter did not understand the command."
            case .stopped: "The request was interrupted."
            case .busError(let text): "Vehicle bus error: \(text)"
            case .malformed(let text): "Unexpected reply: \(text)"
            case .timeout: "The adapter did not reply in time."
            }
        }
    }

    /// Splits a raw reply into clean upper-case lines, dropping the `>` prompt, status chatter and blank lines.
    static func lines(_ raw: String) -> [String] {
        raw.replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: ">", with: "")
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces).uppercased() }
            .filter { !$0.isEmpty && $0 != "SEARCHING..." && !$0.hasPrefix("BUS INIT") }
    }

    /// Throws the adapter's error, if the reply is one.
    static func checkForError(_ raw: String) throws {
        let text = lines(raw).joined(separator: " ")
        if text.contains("NO DATA") { throw ReplyError.noData }
        if text.contains("UNABLE TO CONNECT") { throw ReplyError.unableToConnect }
        if text.contains("STOPPED") { throw ReplyError.stopped }
        for marker in ["CAN ERROR", "BUS ERROR", "BUS BUSY", "FB ERROR", "DATA ERROR", "BUFFER FULL"] where text.contains(marker) {
            throw ReplyError.busError(marker)
        }
        if text == "?" { throw ReplyError.unknownCommand }
    }

    /// Hex text to bytes. Spaces are ignored; odd lengths and non-hex text return nil.
    static func bytes(fromHex hex: String) -> [UInt8]? {
        let compact = hex.filter { !$0.isWhitespace }
        guard !compact.isEmpty, compact.count.isMultiple(of: 2) else { return nil }
        var result: [UInt8] = []
        result.reserveCapacity(compact.count / 2)
        var index = compact.startIndex
        while index < compact.endIndex {
            let next = compact.index(index, offsetBy: 2)
            guard let byte = UInt8(compact[index..<next], radix: 16) else { return nil }
            result.append(byte)
            index = next
        }
        return result
    }

    /// The reply's payload bytes, with ISO 15765 multi-frame lines (`0:`, `1:` …) joined in order
    /// and the frame-length line dropped.
    static func payloadFrames(_ raw: String) -> [[UInt8]] {
        let all = lines(raw)
        let multiFrame = all.contains { $0.range(of: #"^[0-9A-F]:"#, options: .regularExpression) != nil }
        if multiFrame {
            var joined: [UInt8] = []
            for line in all {
                guard let colon = line.firstIndex(of: ":") else { continue }   // the length line, e.g. "00A"
                if let bytes = bytes(fromHex: String(line[line.index(after: colon)...])) { joined += bytes }
            }
            return joined.isEmpty ? [] : [joined]
        }
        return all.compactMap { bytes(fromHex: $0) }
    }

    /// Data bytes after the `0x40 + mode` (and PID) header, from the first ECU that answered.
    static func dataBytes(_ raw: String, mode: UInt8, pid: UInt8? = nil) throws -> [UInt8] {
        try checkForError(raw)
        let header: [UInt8] = [0x40 + mode] + (pid.map { [$0] } ?? [])
        for frame in payloadFrames(raw) {
            if let start = frame.firstRange(of: header) {
                return Array(frame[start.upperBound...])
            }
        }
        throw ReplyError.malformed(lines(raw).joined(separator: " "))
    }

    /// Battery voltage from `ATRV`, e.g. "12.6V".
    static func voltage(_ raw: String) throws -> Double {
        try checkForError(raw)
        let text = lines(raw).joined().replacingOccurrences(of: "V", with: "")
        guard let value = Double(text), (0...40).contains(value) else {
            throw ReplyError.malformed(text)
        }
        return value
    }

    /// Trouble codes from a mode 03 (stored) or 07 (pending) reply.
    /// Handles CAN replies, which carry a count byte, and older protocols, which pad each line to three codes.
    static func troubleCodes(_ raw: String, mode: UInt8) throws -> [String] {
        do { try checkForError(raw) } catch ReplyError.noData { return [] }
        let header = 0x40 + mode
        var codes: [String] = []
        for frame in payloadFrames(raw) {
            guard let start = frame.firstIndex(of: header) else { continue }
            var rest = Array(frame[frame.index(after: start)...])
            if !rest.count.isMultiple(of: 2) {      // CAN: the first byte counts the codes
                let count = Int(rest.removeFirst())
                rest = Array(rest.prefix(count * 2))
            }
            for pair in stride(from: 0, to: rest.count - 1, by: 2) {
                if let code = DTCDecoder.decode(rest[pair], rest[pair + 1]), !codes.contains(code) {
                    codes.append(code)
                }
            }
        }
        return codes
    }

    /// True when the adapter confirmed a command.
    static func isOK(_ raw: String) -> Bool {
        lines(raw).contains { $0.hasSuffix("OK") }
    }

    /// The protocol name from `ATDP`, without the "AUTO, " prefix.
    static func protocolName(_ raw: String) -> String {
        let text = lines(raw).last ?? ""
        return text.hasPrefix("AUTO, ") ? String(text.dropFirst(6)) : text
    }
}
