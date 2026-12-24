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

    // MARK: CAN with headers on (ATH1)

    /// One complete message from one control unit, after ISO 15765-2 frames are joined.
    struct ECUMessage: Equatable, Sendable {
        /// The CAN identifier the unit answered from, e.g. "7E8" or "18DAF110".
        let ecu: String
        let payload: [UInt8]
    }

    /// Splits a CAN reply read with headers on into one message per control unit.
    /// Single frames, first frames and consecutive frames are joined per sender, so two units
    /// answering at once, or one long multi-frame answer, are never mixed up.
    /// Lines that are not frames (NO DATA, errors, echoes) are skipped.
    static func canMessages(_ raw: String) -> [ECUMessage] {
        var order: [String] = []
        var buffers: [String: (expected: Int, data: [UInt8])] = [:]
        var done: [String: [[UInt8]]] = [:]
        for line in lines(raw) {
            let compact = line.filter { !$0.isWhitespace }
            // 11-bit identifiers take 3 hex digits, so the line has an odd length; 29-bit take 8.
            let idLength = compact.count.isMultiple(of: 2) ? 8 : 3
            guard compact.count > idLength + 2,
                  compact.allSatisfy(\.isHexDigit),
                  let frame = bytes(fromHex: String(compact.dropFirst(idLength))), let pci = frame.first
            else { continue }
            let ecu = String(compact.prefix(idLength))
            if !order.contains(ecu) { order.append(ecu) }
            switch pci >> 4 {
            case 0x0:                                   // single frame
                let length = Int(pci & 0x0F)
                guard length > 0, frame.count > length else { continue }
                done[ecu, default: []].append(Array(frame[1...length]))
            case 0x1:                                   // first frame
                guard frame.count >= 2 else { continue }
                let length = Int(pci & 0x0F) << 8 | Int(frame[1])
                buffers[ecu] = (length, Array(frame.dropFirst(2)))
            case 0x2:                                   // consecutive frame
                guard var buffer = buffers[ecu] else { continue }
                buffer.data += frame.dropFirst()
                if buffer.data.count >= buffer.expected {
                    done[ecu, default: []].append(Array(buffer.data.prefix(buffer.expected)))
                    buffers[ecu] = nil
                } else {
                    buffers[ecu] = buffer
                }
            default: continue                           // flow control or unknown
            }
        }
        // A multi-frame answer that was cut short is still returned, so its codes are not lost.
        for (ecu, buffer) in buffers where !buffer.data.isEmpty { done[ecu, default: []].append(buffer.data) }
        return order.flatMap { ecu in (done[ecu] ?? []).map { ECUMessage(ecu: ecu, payload: $0) } }
    }

    /// Codes in one mode 03, 07 or 0A CAN message: mode byte, count, then two bytes per code.
    static func troubleCodes(payload: [UInt8], mode: UInt8) -> [String]? {
        guard payload.first == 0x40 + mode else { return nil }
        let rest = Array(payload.dropFirst(2))
        let count = payload.count > 1 ? Int(payload[1]) : 0
        var codes: [String] = []
        for pair in stride(from: 0, to: min(rest.count, count * 2) - 1, by: 2) {
            if let code = DTCDecoder.decode(rest[pair], rest[pair + 1]), !codes.contains(code) { codes.append(code) }
        }
        return codes
    }

    /// Engine warning light and stored-code count from a mode 01 PID 01 message.
    static func monitorStatus(payload: [UInt8]) -> (milOn: Bool, count: Int)? {
        guard payload.count >= 3, payload[0] == 0x41, payload[1] == 0x01 else { return nil }
        return (payload[2] & 0x80 != 0, Int(payload[2] & 0x7F))
    }

    /// One code from a UDS ReadDTCInformation reply.
    struct UDSCode: Equatable, Sendable {
        let code: String
        /// ISO 14229 failure type byte, e.g. 0x1A.
        let failureType: UInt8
        let status: UInt8
        var isConfirmed: Bool { status & 0x08 != 0 }
        var isPending: Bool { status & 0x04 != 0 }
        var isFailingNow: Bool { status & 0x01 != 0 }
    }

    /// Answer to a UDS request: the codes, or nil when the unit refused (negative response 7F).
    static func udsCodes(payload: [UInt8]) -> [UDSCode]? {
        guard payload.count >= 3, payload[0] == 0x59, payload[1] == 0x02 else { return nil }
        let rest = Array(payload.dropFirst(3))
        var codes: [UDSCode] = []
        for start in stride(from: 0, to: rest.count - 3, by: 4) {
            let status = rest[start + 3]
            guard status & 0x0D != 0, let code = DTCDecoder.decode(rest[start], rest[start + 1]) else { continue }
            codes.append(UDSCode(code: code, failureType: rest[start + 2], status: status))
        }
        return codes
    }

    /// The request header that reaches the unit which answered from `ecu`, for physical addressing.
    static func requestHeader(forResponse ecu: String) -> String? {
        if ecu.count == 3, let id = UInt16(ecu, radix: 16), (0x7E8...0x7EF).contains(id) {
            return String(format: "%03X", id - 8)
        }
        if ecu.count == 8, ecu.hasPrefix("18DAF1") { return "18DA" + ecu.suffix(2) + "F1" }
        return nil
    }

    /// A plain name for the unit, e.g. "Engine (7E8)".
    static func moduleName(_ ecu: String) -> String {
        let suffix = ecu.count == 8 ? String(ecu.suffix(2)) : ecu
        let name: String
        switch suffix {
        case "7E8", "10": name = "Engine"
        case "7E9", "18": name = "Transmission"
        default: name = "Control unit"
        }
        return "\(name) (\(ecu))"
    }
}
